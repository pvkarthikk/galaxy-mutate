import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';

import '../domain/arena_constants.dart';
import '../domain/combat/damage_resolver.dart';
import '../domain/combat/element_type.dart';
import '../domain/combat/enemy_archetype.dart';
import '../domain/combat/hit_event.dart';
import '../domain/combat/run_state.dart';
import '../domain/combat/stage_director.dart';
import '../domain/combat/status_effect.dart';
import '../domain/combat/target_priority.dart';
import '../domain/combat/target_selector.dart';
import '../domain/combat/wave_spec.dart';
import '../domain/draft/card_draft_engine.dart';
import '../domain/draft/draft_card.dart';
import '../domain/hive/hive_config.dart';
import '../domain/hive/hive_evolution_engine.dart';
import '../domain/hive/mutations.dart';
import '../domain/hive/telemetry_tracker.dart';
import '../domain/progression/meta_upgrades.dart';
import '../domain/progression/run_outcome.dart';
import '../domain/progression/stage_catalog.dart';
import '../domain/synergy/element_reaction.dart';
import '../domain/synergy/fusion_matrix.dart';
import '../domain/synergy/fusion_models.dart';
import '../domain/tutorial/tutorial_catalog.dart';
import '../domain/weapons/weapon_catalog.dart';
import '../domain/weapons/weapon_id.dart';
import 'aegis_hive_world.dart';
import 'debug/performance_monitor.dart';
import 'entities/enemy_component.dart';
import 'entities/guardian_projectile_component.dart';
import 'vfx/beam_vfx_component.dart';
import 'vfx/floating_callout_component.dart';
import 'vfx/hazard_zone_component.dart';
import 'vfx/pooled_particle_component.dart';
import 'vfx/pooled_projectile_component.dart';
import 'weapons/turret_component.dart';

/// Root Flame game for Aegis Hive running on a fixed 450x800 portrait arena.
class AegisHiveGame extends FlameGame<AegisHiveWorld> {
  /// Creates an [AegisHiveGame] configured for [stageNumber] and optional seed.
  AegisHiveGame({
    this.stageNumber = 1,
    int? randomSeed,
    this.autoStartWaves = true,
    this.autoOpenDraftOnLevelUp = true,
    HiveConfig hiveConfig = const HiveConfig.standard(),
    SwarmWaveConfig swarmConfig = const SwarmWaveConfig.standard(),
    this.customWaves,
    this.initialDamageMutation,
    this.tutorialLessonId,
    this.initialLoadout = const <int, ({WeaponId weaponId, int level})>{},
    this.runModifiers = const RunModifiers.defaults(),
    Iterable<WeaponPairKey> initialDiscoveredFusions = const <WeaponPairKey>[],
    this.isGodModeSession = false,
    bool showFloatingCallouts = true,
    bool reducedVfx = false,
    int? maxActiveEnemies,
    this.maxActiveProjectiles = 180,
    bool? enablePerformanceMonitor,
    this.dailyChallengeDateKey,
    this.onRunFinished,
    this.onComboDiscovered,
  }) : _randomSeed = randomSeed,
       _maxActiveEnemies =
           maxActiveEnemies ?? swarmConfig.maxSimultaneousEnemies,
       _initialDiscoveredFusions = Set<WeaponPairKey>.unmodifiable(
         initialDiscoveredFusions,
       ),
       _vfxRandom = math.Random((randomSeed ?? 0) + 97),
       swarmConfigNotifier = ValueNotifier<SwarmWaveConfig>(swarmConfig),
       floatingCalloutsEnabled = ValueNotifier<bool>(showFloatingCallouts),
       reducedVfxEnabled = ValueNotifier<bool>(reducedVfx),
       hiveEngine = HiveEvolutionEngine(config: hiveConfig),
       draftEngine = CardDraftEngine(
         random: randomSeed == null ? null : math.Random(randomSeed + 31),
       ),
       runStateNotifier = ValueNotifier<RunState>(
         RunState.initial(
           stageNumber: stageNumber,
           domeMaxHp: runModifiers.domeMaxHp,
           domeMaxShield: runModifiers.domeMaxShield,
           shieldRegenPerSecond: runModifiers.shieldRegenPerSecond,
           totalWaves: customWaves?.length ?? StageWaveCatalog.totalWaves,
           startingRerolls: runModifiers.startingRerolls,
           infiniteRerolls: runModifiers.infiniteRerolls,
           baseGuardianDamageMultiplier:
               runModifiers.baseGuardianDamageMultiplier,
         ),
       ),
       super(
         world: AegisHiveWorld(),
         camera: CameraComponent.withFixedResolution(
           width: ArenaConstants.worldWidth,
           height: ArenaConstants.worldHeight,
         ),
       ) {
    _stageDirector = StageDirector(
      waves:
          customWaves ??
          StageWaveCatalog.buildStageWaves(
            stageNumber: stageNumber,
            swarmConfig: swarmConfig,
          ),
      seed: randomSeed,
      waveBuilder: customWaves == null
          ? (cfg) => StageWaveCatalog.buildStageWaves(
              stageNumber: stageNumber,
              swarmConfig: cfg,
            )
          : null,
    );
    hiveScanNotifier = ValueNotifier<HiveScanState>(hiveEngine.scanState);
    damageResolver = _createDamageResolver();
    discoveryTracker = ComboDiscoveryTracker(
      initialDiscovered: initialDiscoveredFusions,
      onDiscovery: (event) {
        if (!_isDisposed) {
          latestSynergyCallout.value = 'DISCOVERED: ${event.pairName}';
        }
        onComboDiscovered?.call(event);
      },
    );
    payloadDispatcher = PayloadDispatcher(discoveryTracker: discoveryTracker);
    performanceMonitor = PerformanceMonitor(enabled: enablePerformanceMonitor);
  }

  /// Hard re-entrancy bound on nested [processEnemyHit] invocations.
  static const int maxHitChainDepth = 2;

  /// Base deep-space background color used behind the viewport and scaffold.
  static const Color spaceBackgroundColor = Color(0xFF050814);

  /// Canonical neon accent colors for each [ElementType].
  static Color colorForElement(ElementType element) {
    return switch (element) {
      ElementType.kinetic => const Color(0xFF93C5FD),
      ElementType.thermal => const Color(0xFFFF7B54),
      ElementType.electric => const Color(0xFF38BDF8),
      ElementType.energy => const Color(0xFFF472B6),
      ElementType.swarmControl => const Color(0xFFA78BFA),
    };
  }

  /// 1-based stage index for wave scaling.
  final int stageNumber;

  final int? _randomSeed;

  /// Optional initial turret loadout equipped during [onLoad].
  final Map<int, ({WeaponId weaponId, int level})> initialLoadout;

  /// Meta-progression and chip modifiers applied to this run.
  final RunModifiers runModifiers;

  /// Whether this combat run is executing inside ephemeral God Mode.
  final bool isGodModeSession;

  /// Optional custom waves overriding the default 15-wave schedule.
  final List<WaveSpec>? customWaves;

  /// Optional Axis-1 mutation applied at Wave 1 (e.g. in Training Stage T-3).
  final DamageMutationId? initialDamageMutation;

  /// Active Commander Academy lesson identifier, or `null` in normal stages.
  final TutorialLessonId? tutorialLessonId;

  /// Hard upper bound on simultaneous active enemies spawned by [StageDirector].
  int get maxActiveEnemies => _maxActiveEnemies;

  int _maxActiveEnemies;

  /// Reactive live Swarm configuration driving wave density & simultaneous caps.
  final ValueNotifier<SwarmWaveConfig> swarmConfigNotifier;

  /// Soft cap on simultaneous active pooled projectiles to bound peak workload.
  final int maxActiveProjectiles;

  /// Whether another pooled projectile can be spawned below [maxActiveProjectiles].
  bool get canSpawnPooledProjectile =>
      projectilePool.activeCount < maxActiveProjectiles;

  /// Invoked once when the run ends in victory or defeat.
  final void Function(RunOutcomeSummary outcome)? onRunFinished;

  /// Invoked whenever a new Layer-2 fusion pair is discovered.
  final void Function(ComboDiscoveryEvent event)? onComboDiscovered;

  /// Optional Daily Seeded Challenge `YYYY-MM-DD` key for run tracking.
  final String? dailyChallengeDateKey;

  final Set<WeaponPairKey> _initialDiscoveredFusions;
  bool _runOutcomeEmitted = false;

  /// Whether [update] drives the 15-wave [StageDirector] automatically.
  final bool autoStartWaves;

  /// Whether reaching the XP threshold automatically opens the 3-card draft.
  final bool autoOpenDraftOnLevelUp;

  /// Layer-1 cross-element reaction evaluator.
  final ElementReactionEngine reactionEngine = ElementReactionEngine();

  /// Live run telemetry tracker for Hive adaptation and post-run breakdown.
  final TelemetryTracker telemetryTracker = TelemetryTracker();

  /// Configurable 2-axis Hive evolution engine.
  final HiveEvolutionEngine hiveEngine;

  /// Anti-RNG 3-card roguelike level-up draft engine.
  late CardDraftEngine draftEngine;

  /// Reactive Hive scan and mutation state for HUD chips and progress bar.
  late final ValueNotifier<HiveScanState> hiveScanNotifier;

  /// Active 3-card draft modal offer, or `null` when closed.
  final ValueNotifier<List<DraftCard>?> activeDraftOffer =
      ValueNotifier<List<DraftCard>?>(null);

  /// Centralized combat damage, status-tag, and reaction pipeline.
  late DamageResolver damageResolver;

  /// Tracks unique fusion pairs discovered during play.
  late final ComboDiscoveryTracker discoveryTracker;

  /// Layer-2 Trigger × Donated Mini-Payload dispatcher (`maxDepth = 1`).
  late final PayloadDispatcher payloadDispatcher;

  /// Object pool for high-frequency weapon projectiles.
  final ProjectilePool projectilePool = ProjectilePool();

  /// Object pool for spark particles.
  final ParticlePool particlePool = ParticlePool();

  /// Object pool for floating combat damage and reaction callouts.
  final FloatingCalloutPool floatingCalloutPool = FloatingCalloutPool();

  /// Whether floating combat damage/reaction callouts render inside arena.
  final ValueNotifier<bool> floatingCalloutsEnabled;

  /// Whether reduced-motion / reduced-particle accessibility mode is active.
  final ValueNotifier<bool> reducedVfxEnabled;

  /// Latest finished run outcome emitted on Victory or Defeat.
  final ValueNotifier<RunOutcomeSummary?> latestRunOutcome =
      ValueNotifier<RunOutcomeSummary?>(null);

  /// Reactive combat state listened to by the Flutter HUD overlay.
  final ValueNotifier<RunState> runStateNotifier;

  /// Reactive latest reaction or fusion callout shown briefly in the HUD.
  final ValueNotifier<String?> latestSynergyCallout = ValueNotifier<String?>(
    null,
  );

  /// Revision counter bumped whenever equipped turrets or fusions change.
  final ValueNotifier<int> loadoutRevision = ValueNotifier<int>(0);

  /// Whether God-Shield invulnerability is active inside Combo Lab.
  final ValueNotifier<bool> godShieldNotifier = ValueNotifier<bool>(false);

  /// Development-only combat and frame telemetry monitor (disabled in release).
  late final PerformanceMonitor performanceMonitor;

  /// Whether the development-only live performance overlay is visible.
  final ValueNotifier<bool> showDevPerfOverlay = ValueNotifier<bool>(false);

  late StageDirector _stageDirector;
  final List<EnemyComponent> _activeEnemies = <EnemyComponent>[];
  final Map<int, TurretComponent> _equippedTurrets = <int, TurretComponent>{};
  EnemyComponent? _cachedTarget;
  bool _targetCacheValid = false;
  math.Random _vfxRandom;
  int _enemySequence = 0;
  int _activeHitDepth = 0;
  double _combatElapsedSeconds = 0.0;
  double _calloutClearTimer = 0.0;
  double _shakeTimeRemaining = 0.0;
  double _shakeIntensity = 0.0;
  bool _isLoadedOnce = false;
  bool _isDisposed = false;

  DamageResolver _createDamageResolver() {
    return DamageResolver(
      random: _randomSeed == null ? null : math.Random(_randomSeed),
      reactionEngine: reactionEngine,
      hiveEngine: hiveEngine,
      reactionDamageMultiplier: runModifiers.reactionDamageMultiplier,
      counterWeaknessBonusMultiplier:
          runModifiers.counterWeaknessBonusMultiplier,
    );
  }

  /// Triggers a subtle damped camera shake in viewport coordinates.
  void triggerCameraShake({
    double intensity = 4.0,
    double durationSeconds = 0.16,
  }) {
    if (reducedVfxEnabled.value || intensity <= 0 || durationSeconds <= 0) {
      return;
    }
    _shakeIntensity = math.max(_shakeIntensity, intensity);
    _shakeTimeRemaining = math.max(_shakeTimeRemaining, durationSeconds);
  }

  /// Toggles floating damage and reaction callouts in arena.
  void toggleFloatingCallouts() {
    setFloatingCalloutsEnabled(!floatingCalloutsEnabled.value);
  }

  /// Updates whether floating damage and reaction callouts are enabled.
  void setFloatingCalloutsEnabled(bool enabled) {
    floatingCalloutsEnabled.value = enabled;
  }

  /// Toggles reduced-motion / reduced-particle accessibility mode.
  void toggleReducedVfx() {
    setReducedVfx(!reducedVfxEnabled.value);
  }

  /// Updates whether reduced-motion / reduced-particle mode is active.
  void setReducedVfx(bool enabled) {
    reducedVfxEnabled.value = enabled;
    if (enabled) {
      _shakeTimeRemaining = 0.0;
      _shakeIntensity = 0.0;
      camera.viewfinder.position = Vector2.zero();
    }
  }

  /// Current immutable [RunState] snapshot.
  RunState get runState => runStateNotifier.value;

  /// Whether combat updates, movement, and cooldowns are currently paused.
  bool get isSimulationPaused =>
      runState.status != RunStatus.active ||
      runState.isPaused ||
      activeDraftOffer.value != null;

  /// Active weapon fire-rate multiplier (`2.0` during Overdrive Pulse).
  double get fireRateMultiplier => runState.overdriveUlt.isActive ? 2.0 : 1.0;

  /// Whether any equipped pair of Lv.2+ turrets is ready to fuse.
  bool get hasEligibleFusionAvailable =>
      draftEngine.eligibleUnfusedPairs(_buildDraftContext()).isNotEmpty;

  /// Elapsed active combat time in seconds.
  double get combatElapsedSeconds => _combatElapsedSeconds;

  /// Read-only view of currently active enemies in the world.
  List<EnemyComponent> get activeEnemies =>
      List<EnemyComponent>.unmodifiable(_activeEnemies);

  /// Read-only view of mounted turrets indexed by dome slot (`0..3`).
  Map<int, TurretComponent> get equippedTurrets =>
      Map<int, TurretComponent>.unmodifiable(_equippedTurrets);

  /// Active fusion pairs managed by [payloadDispatcher].
  Set<WeaponPairKey> get activeFusions => payloadDispatcher.activeFusions;

  /// All fusion pairs discovered so far in this session.
  Set<WeaponPairKey> get discoveredFusions => discoveryTracker.discoveredPairs;

  /// Active wave director pacing spawns across Waves 1–15.
  StageDirector get stageDirector => _stageDirector;

  /// Whether the commander can immediately trigger the next wave early.
  bool get canCallNextWaveEarly =>
      !_isDisposed &&
      autoStartWaves &&
      !isSimulationPaused &&
      _stageDirector.canCallNextWaveEarly;

  /// Immediately summons the next wave without waiting for active foes to fall.
  bool callNextWaveEarly() {
    if (!canCallNextWaveEarly || !_stageDirector.callNextWaveEarly()) {
      return false;
    }
    final nextWave = _stageDirector.currentWaveNumber;
    runStateNotifier.value = runState.advanceWave(nextWave);
    hiveScanNotifier.value = hiveEngine.onWaveStarted(
      nextWave,
      telemetryTracker,
    );
    _setSynergyCallout('WAVE $nextWave INCOMING!');
    return true;
  }

  /// Updates Swarm density, enemy cap, and spawn cadence live mid-run.
  void updateLiveSwarmConfig(SwarmWaveConfig next) {
    if (_isDisposed) {
      return;
    }
    swarmConfigNotifier.value = next;
    _maxActiveEnemies = next.maxSimultaneousEnemies;
    _stageDirector.updateLiveSwarmConfig(next);
  }

  /// Pairs of equipped dome slot indices connected by active fusions.
  List<({int slotA, int slotB, ElementType elementA, ElementType elementB})>
  get activeFusionSlotLinks {
    final slots = _equippedTurrets.keys.toList()..sort();
    final links =
        <
          ({int slotA, int slotB, ElementType elementA, ElementType elementB})
        >[];
    for (var i = 0; i < slots.length; i++) {
      for (var j = i + 1; j < slots.length; j++) {
        final slotA = slots[i];
        final slotB = slots[j];
        final tA = _equippedTurrets[slotA]!;
        final tB = _equippedTurrets[slotB]!;
        if (tA.definition.id == tB.definition.id) {
          continue;
        }
        final key = WeaponPairKey(tA.definition.id, tB.definition.id);
        if (payloadDispatcher.activeFusions.contains(key)) {
          links.add((
            slotA: slotA,
            slotB: slotB,
            elementA: tA.definition.element,
            elementB: tB.definition.element,
          ));
        }
      }
    }
    return links;
  }

  @override
  Color backgroundColor() => spaceBackgroundColor;

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    await super.onLoad();
    if (_isLoadedOnce || _isDisposed) {
      return;
    }
    _isLoadedOnce = true;
    for (final entry in initialLoadout.entries) {
      equipTurret(entry.key, entry.value.weaponId, level: entry.value.level);
    }
    if (initialLoadout.isEmpty && runModifiers.hasTurretStartChip) {
      equipTurret(1, runModifiers.starterTurretWeapon, level: 1);
    }
    if (initialLoadout.isNotEmpty) {
      activateAllEligibleFusions();
    }
    if (initialDamageMutation != null) {
      hiveEngine.applyDamageMutation(initialDamageMutation!);
      hiveScanNotifier.value = hiveEngine.scanState;
    }
  }

  /// Equips or replaces the weapon turret in dome slot [slotIndex] (`0..3`).
  TurretComponent equipTurret(
    int slotIndex,
    WeaponId weaponId, {
    int level = 1,
  }) {
    RangeError.checkValueInInterval(slotIndex, 0, 3, 'slotIndex');
    final definition = WeaponCatalog.definitionFor(weaponId);
    final existing = _equippedTurrets[slotIndex];
    if (existing != null) {
      existing.setWeapon(definition, level: level);
      loadoutRevision.value++;
      return existing;
    }

    final turret = TurretComponent(
      slotIndex: slotIndex,
      initialDefinition: definition,
      level: level,
    );
    _equippedTurrets[slotIndex] = turret;
    world.add(turret);
    loadoutRevision.value++;
    return turret;
  }

  /// Upgrades the turret in [slotIndex] by 1 level if equipped.
  void upgradeTurret(int slotIndex) {
    final turret = _equippedTurrets[slotIndex];
    if (turret == null) {
      return;
    }
    turret.upgrade();
    loadoutRevision.value++;
  }

  /// Removes any turret mounted in [slotIndex].
  void removeTurret(int slotIndex) {
    final removed = _equippedTurrets.remove(slotIndex);
    if (removed != null) {
      removed.removeFromParent();
      loadoutRevision.value++;
    }
  }

  /// Activates a Layer-2 Fusion pair between distinct weapons [a] and [b].
  bool activateFusion(WeaponId a, WeaponId b) {
    final added = payloadDispatcher.activateFusion(a, b);
    if (added) {
      loadoutRevision.value++;
    }
    return added;
  }

  /// Enables or disables Fortress Dome invulnerability (God Mode Combo Lab).
  void setGodShield(bool enabled) {
    godShieldNotifier.value = enabled;
    runStateNotifier.value = runState.setGodShieldEnabled(enabled);
  }

  /// Toggles Fortress Dome invulnerability (God Mode Combo Lab).
  void toggleGodShield() => setGodShield(!godShieldNotifier.value);

  /// Equips both [a] and [b] at Lv.2+ and activates their live Fusion Pair.
  void labEquipAndFusePair(WeaponId a, WeaponId b) {
    if (a == b) {
      return;
    }

    int? slotA;
    int? slotB;
    for (final entry in _equippedTurrets.entries) {
      if (entry.value.definition.id == a && slotA == null) {
        slotA = entry.key;
      } else if (entry.value.definition.id == b && slotB == null) {
        slotB = entry.key;
      }
    }

    slotA ??= _pickLabSlot(
      excludeSlot: slotB,
      preferredOrder: const [1, 2, 0, 3],
    );
    slotB ??= _pickLabSlot(
      excludeSlot: slotA,
      preferredOrder: const [2, 1, 3, 0],
    );

    final levelA = math.max(2, _equippedTurrets[slotA]?.level ?? 2);
    final levelB = math.max(2, _equippedTurrets[slotB]?.level ?? 2);
    equipTurret(slotA, a, level: levelA);
    equipTurret(slotB, b, level: levelB);
    activateFusion(a, b);
    loadoutRevision.value++;
    _setSynergyCallout('LAB FUSION: ${FusionCatalog.pairFor(a, b).pairName}');
  }

  int _pickLabSlot({
    required int? excludeSlot,
    required List<int> preferredOrder,
  }) {
    for (final slot in preferredOrder) {
      if (slot != excludeSlot && !_equippedTurrets.containsKey(slot)) {
        return slot;
      }
    }
    for (final slot in preferredOrder) {
      if (slot != excludeSlot) {
        return slot;
      }
    }
    return 0;
  }

  /// Toggles an Axis-1 Damage Mutation live in God Mode Combo Lab.
  void labToggleDamageMutation(DamageMutationId id) {
    hiveEngine.toggleDamageMutation(id);
    hiveScanNotifier.value = hiveEngine.scanState;
  }

  /// Toggles an Axis-2 Behavioral Mutation live in God Mode Combo Lab.
  void labToggleBehavioralMutation(BehavioralMutationId id) {
    final next = hiveEngine.activeBehavioralMutation == id ? null : id;
    hiveEngine.setBehavioralMutation(next);
    hiveScanNotifier.value = hiveEngine.scanState;
  }

  /// Activates fusions for all distinct equipped weapon pairs at Lv.2+.
  int activateAllEligibleFusions() {
    final turrets = _equippedTurrets.values.toList(growable: false);
    var activatedCount = 0;
    for (var i = 0; i < turrets.length; i++) {
      for (var j = i + 1; j < turrets.length; j++) {
        final a = turrets[i];
        final b = turrets[j];
        if (FusionCatalog.isEligiblePair(
          a: a.definition.id,
          levelA: a.level,
          b: b.definition.id,
          levelB: b.level,
        )) {
          if (payloadDispatcher.activateFusion(
            a.definition.id,
            b.definition.id,
          )) {
            activatedCount++;
          }
        }
      }
    }
    if (activatedCount > 0) {
      loadoutRevision.value++;
    }
    return activatedCount;
  }

  /// Processes a structured [DamageRequest] against [enemy] via [DamageResolver],
  /// triggering Layer-1 reactions and Layer-2 donated mini-payloads.
  HitEvent processEnemyHit(EnemyComponent enemy, DamageRequest request) {
    if (_isDisposed ||
        enemy.isDead ||
        enemy.isRemoving ||
        !enemy.isMounted ||
        _activeHitDepth > maxHitChainDepth) {
      return HitEvent(
        targetEnemyId: enemy.enemyId,
        element: request.element,
        sourceWeaponId: request.sourceWeaponId,
        rawDamage: 0.0,
        finalDamage: 0.0,
        isCrit: false,
        isKill: false,
        appliedTag: null,
        isReactionDamage: request.isReactionDamage,
        recursionDepth: request.recursionDepth,
        targetX: enemy.position.x,
        targetY: enemy.position.y,
      );
    }

    _activeHitDepth++;
    try {
      final hit = damageResolver.resolve(
        request: request,
        targetCurrentHp: enemy.currentHp,
        targetStatuses: enemy.statuses,
        elapsedTimeSeconds: _combatElapsedSeconds,
      );
      performanceMonitor.recordHit();

      if (hit.finalDamage > 0) {
        telemetryTracker.recordDamage(hit.element, hit.finalDamage);
        if (!request.isReactionDamage) {
          final impactColor = colorForElement(hit.element);
          particlePool.spawnBurst(
            world,
            origin: Vector2(hit.targetX, hit.targetY),
            color: impactColor,
            count: reducedVfxEnabled.value ? 1 : (hit.isCrit ? 4 : 2),
            speed: hit.isCrit ? 120.0 : 80.0,
            radius: hit.isCrit ? 2.6 : 1.9,
          );
          if (enemy.stats.isBoss && hit.isCrit) {
            triggerCameraShake(intensity: 2.8, durationSeconds: 0.10);
          }
          if (floatingCalloutsEnabled.value &&
              hit.finalDamage >= 1.0 &&
              (hit.isCrit || hit.isKill || enemy.stats.isBoss)) {
            floatingCalloutPool.spawnCallout(
              world,
              text: '${hit.finalDamage.round()}${hit.isCrit ? '!' : ''}',
              origin: Vector2(
                hit.targetX + (_vfxRandom.nextDouble() - 0.5) * 14.0,
                hit.targetY - 12.0,
              ),
              color: hit.isCrit ? const Color(0xFFFFD166) : impactColor,
              fontSize: hit.isCrit ? 12.5 : 10.5,
            );
          }
        }
      }

      if (!enemy.isDead) {
        enemy.applyRawDamage(hit.finalDamage);
      }

      if (hit.finalDamage > 0 || hit.appliedTag != null) {
        for (final reaction in hit.triggeredReactions) {
          _realizeReaction(reaction, primaryEnemy: enemy, hit: hit);
        }

        final payloadCommands = payloadDispatcher.onHitEvent(
          hit,
          elapsedTimeSeconds: _combatElapsedSeconds,
        );
        final synergyCount =
            hit.triggeredReactions.length + payloadCommands.length;
        if (synergyCount > 0) {
          performanceMonitor.recordSynergyActivation(synergyCount);
        }
        for (final command in payloadCommands) {
          _realizePayloadCommand(command, primaryEnemy: enemy);
        }
      }

      return hit;
    } finally {
      _activeHitDepth--;
    }
  }

  void _realizeReaction(
    ElementReactionTrigger reaction, {
    required EnemyComponent primaryEnemy,
    required HitEvent hit,
  }) {
    _setSynergyCallout(reaction.spec.displayName);
    triggerCameraShake(intensity: 3.5, durationSeconds: 0.14);

    final origin = Vector2(reaction.x, reaction.y);
    final accent = colorForElement(reaction.spec.elementB);
    if (floatingCalloutsEnabled.value) {
      floatingCalloutPool.spawnCallout(
        world,
        text: reaction.spec.displayName.toUpperCase(),
        origin: Vector2(origin.x, origin.y - 18.0),
        color: accent,
        fontSize: 11.5,
        durationSeconds: 0.72,
      );
    }
    world.add(
      ShockwaveRingComponent(
        center: origin,
        color: accent,
        startRadius: 10.0,
        endRadius: reaction.spec.aoeRadius,
        durationSeconds: 0.28,
        strokeWidth: 3.4,
      ),
    );
    particlePool.spawnBurst(
      world,
      origin: origin,
      color: accent,
      count: reducedVfxEnabled.value ? 1 : 7,
      speed: 140.0,
    );

    if (reaction.spec.knockback > 0 && !primaryEnemy.isDead) {
      primaryEnemy.applyKnockback(reaction.spec.knockback);
    }

    final radiusSq = reaction.spec.aoeRadius * reaction.spec.aoeRadius;
    for (final other in List<EnemyComponent>.of(_activeEnemies)) {
      if (!other.isMounted || other.isDead) {
        continue;
      }
      if (other.position.distanceToSquared(origin) > radiusSq) {
        continue;
      }
      if (reaction.spec.pullStrength > 0) {
        other.applyPullTowards(origin, reaction.spec.pullStrength, 0.20);
      }
      if (other.enemyId != primaryEnemy.enemyId) {
        other.applyHit(
          DamageRequest(
            targetEnemyId: other.enemyId,
            baseDamage: reaction.bonusDamage * 0.70,
            element: reaction.spec.elementB,
            applyElementStatus: false,
            isReactionDamage: true,
            recursionDepth: hit.recursionDepth,
            targetX: other.position.x,
            targetY: other.position.y,
          ),
        );
      }
    }
  }

  void _realizePayloadCommand(
    PayloadSpawnCommand command, {
    required EnemyComponent primaryEnemy,
  }) {
    final directional = FusionCatalog.directionalFor(
      command.triggerWeapon,
      command.payloadWeapon,
    );
    _setSynergyCallout('FUSION: ${directional.name}');

    final origin = Vector2(command.originX, command.originY);
    final partnerDef = WeaponCatalog.definitionFor(command.payloadWeapon);
    final elementColor = colorForElement(partnerDef.element);

    switch (command.payloadType) {
      case MiniPayloadType.shrapnelBurst:
        world.add(
          HazardZoneComponent(
            kind: HazardZoneKind.shrapnelMine,
            center: origin,
            element: partnerDef.element,
            sourceWeaponId: command.payloadWeapon,
            radius: 44.0,
            damage: command.damage,
            durationSeconds: 2.2,
            statusDurationSeconds: 2.5,
            statusPotency: 1.0,
            recursionDepth: command.recursionDepth,
          ),
        );

      case MiniPayloadType.miniRailSlug:
        final end = Vector2(origin.x, math.max(0.0, origin.y - 260.0));
        world.add(
          BeamPolylineVfxComponent(
            points: <Vector2>[origin, end],
            color: elementColor,
            strokeWidth: 2.8,
            durationSeconds: 0.16,
          ),
        );
        _damageEnemiesInRadius(
          origin: origin,
          radius: 52.0,
          command: command,
          statusTag: partnerDef.statusTag,
        );

      case MiniPayloadType.emberSaw:
        if (!canSpawnPooledProjectile) {
          break;
        }
        final dir = Vector2(0.75, -0.66)..normalize();
        final saw = projectilePool.acquire()
          ..configure(
            pool: projectilePool,
            kind: ProjectileKind.sawblade,
            element: partnerDef.element,
            sourceWeaponId: command.payloadWeapon,
            statusTag: partnerDef.statusTag,
            startPosition: origin,
            velocity: dir * 290.0,
            speed: 290.0,
            damage: command.damage,
            critChance: 0.10,
            critMultiplier: 1.6,
            statusDuration: 2.5,
            statusPotency: 8.0,
            hitRadius: 9.0,
            areaRadius: 28.0,
            bouncesRemaining: 2,
            recursionDepth: command.recursionDepth,
            lifetimeSeconds: 2.0,
          );
        world.add(saw);

      case MiniPayloadType.microMissile:
        if (!canSpawnPooledProjectile) {
          break;
        }
        final target = _nearestOtherEnemy(
          from: origin,
          excludeId: primaryEnemy.enemyId,
          maxRadius: 220.0,
        );
        final dir = target != null
            ? (target.position - origin).normalized()
            : Vector2(0, -1);
        final missile = projectilePool.acquire()
          ..configure(
            pool: projectilePool,
            kind: ProjectileKind.missile,
            element: partnerDef.element,
            sourceWeaponId: command.payloadWeapon,
            statusTag: partnerDef.statusTag,
            startPosition: origin,
            velocity: dir * 320.0,
            speed: 320.0,
            damage: command.damage,
            critChance: 0.10,
            critMultiplier: 1.6,
            statusDuration: 2.5,
            statusPotency: 8.0,
            hitRadius: 6.0,
            areaRadius: 42.0,
            specialPower: 1.5,
            targetEnemy: target ?? primaryEnemy,
            recursionDepth: command.recursionDepth,
            lifetimeSeconds: 2.0,
          );
        world.add(missile);

      case MiniPayloadType.arcSpark:
        final jumpTarget =
            _nearestOtherEnemy(
              from: origin,
              excludeId: primaryEnemy.enemyId,
              maxRadius: 150.0,
            ) ??
            (!primaryEnemy.isDead ? primaryEnemy : null);
        if (jumpTarget != null && jumpTarget.isMounted && !jumpTarget.isDead) {
          world.add(
            BeamPolylineVfxComponent(
              points: <Vector2>[origin, jumpTarget.position.clone()],
              color: elementColor,
              strokeWidth: 2.4,
              durationSeconds: 0.16,
              jagged: true,
            ),
          );
          jumpTarget.applyHit(
            DamageRequest(
              targetEnemyId: jumpTarget.enemyId,
              baseDamage: command.damage,
              element: partnerDef.element,
              sourceWeaponId: command.payloadWeapon,
              appliedStatusTag: partnerDef.statusTag,
              statusDurationSeconds: 2.5,
              statusPotency: 1.15,
              recursionDepth: command.recursionDepth,
              targetX: jumpTarget.position.x,
              targetY: jumpTarget.position.y,
            ),
          );
        }

      case MiniPayloadType.miniSkyBolt:
        world.add(
          BeamPolylineVfxComponent(
            points: <Vector2>[Vector2(origin.x, 0), origin],
            color: elementColor,
            strokeWidth: 3.0,
            durationSeconds: 0.18,
            jagged: true,
          ),
        );
        world.add(
          ShockwaveRingComponent(
            center: origin,
            color: elementColor,
            startRadius: 6.0,
            endRadius: 44.0,
            durationSeconds: 0.22,
          ),
        );
        _damageEnemiesInRadius(
          origin: origin,
          radius: 44.0,
          command: command,
          statusTag: partnerDef.statusTag,
        );

      case MiniPayloadType.splitLaserRay:
        final splitTarget =
            _nearestOtherEnemy(
              from: origin,
              excludeId: primaryEnemy.enemyId,
              maxRadius: 150.0,
            ) ??
            (!primaryEnemy.isDead ? primaryEnemy : null);
        if (splitTarget != null &&
            splitTarget.isMounted &&
            !splitTarget.isDead) {
          world.add(
            BeamPolylineVfxComponent(
              points: <Vector2>[origin, splitTarget.position.clone()],
              color: elementColor,
              strokeWidth: 2.2,
              durationSeconds: 0.16,
            ),
          );
          splitTarget.applyHit(
            DamageRequest(
              targetEnemyId: splitTarget.enemyId,
              baseDamage: command.damage,
              element: partnerDef.element,
              sourceWeaponId: command.payloadWeapon,
              appliedStatusTag: partnerDef.statusTag,
              statusDurationSeconds: 2.5,
              statusPotency: 1.2,
              recursionDepth: command.recursionDepth,
              targetX: splitTarget.position.x,
              targetY: splitTarget.position.y,
            ),
          );
        }

      case MiniPayloadType.searingPulse:
        world.add(
          ShockwaveRingComponent(
            center: origin,
            color: elementColor,
            startRadius: 8.0,
            endRadius: 50.0,
            durationSeconds: 0.22,
          ),
        );
        _damageEnemiesInRadius(
          origin: origin,
          radius: 50.0,
          command: command,
          statusTag: partnerDef.statusTag,
          critChance: 0.35,
        );

      case MiniPayloadType.seekerWasp:
        if (!canSpawnPooledProjectile) {
          break;
        }
        final target =
            _nearestOtherEnemy(
              from: origin,
              excludeId: primaryEnemy.enemyId,
              maxRadius: 240.0,
            ) ??
            (!primaryEnemy.isDead ? primaryEnemy : null);
        final dir = target != null
            ? (target.position - origin).normalized()
            : Vector2(0, -1);
        final wasp = projectilePool.acquire()
          ..configure(
            pool: projectilePool,
            kind: ProjectileKind.wasp,
            element: partnerDef.element,
            sourceWeaponId: command.payloadWeapon,
            statusTag: partnerDef.statusTag,
            startPosition: origin,
            velocity: dir * 280.0,
            speed: 280.0,
            damage: command.damage,
            critChance: 0.12,
            critMultiplier: 1.6,
            statusDuration: 2.2,
            statusPotency: 1.0,
            hitRadius: 5.0,
            canSplit: false,
            targetEnemy: target,
            recursionDepth: command.recursionDepth,
            lifetimeSeconds: 2.5,
          );
        world.add(wasp);

      case MiniPayloadType.microVortex:
        world.add(
          HazardZoneComponent(
            kind: HazardZoneKind.gravityWell,
            center: origin,
            element: partnerDef.element,
            sourceWeaponId: command.payloadWeapon,
            radius: 48.0,
            damage: command.damage * 0.45,
            durationSeconds: 1.6,
            tickIntervalSeconds: 0.40,
            statusDurationSeconds: 2.0,
            statusPotency: 1.0,
            pullStrength: 85.0,
            recursionDepth: command.recursionDepth,
          ),
        );
    }
  }

  void _damageEnemiesInRadius({
    required Vector2 origin,
    required double radius,
    required PayloadSpawnCommand command,
    required StatusTag statusTag,
    double critChance = 0.12,
  }) {
    final radiusSq = radius * radius;
    for (final enemy in List<EnemyComponent>.of(_activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      final combined = radius + enemy.stats.radius;
      if (enemy.position.distanceToSquared(origin) <=
          math.max(radiusSq, combined * combined * 0.65)) {
        enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: command.damage,
            element: command.element,
            sourceWeaponId: command.payloadWeapon,
            critChance: critChance,
            appliedStatusTag: statusTag,
            statusDurationSeconds: 2.5,
            statusPotency: 1.0,
            recursionDepth: command.recursionDepth,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
      }
    }
  }

  EnemyComponent? _nearestOtherEnemy({
    required Vector2 from,
    required String excludeId,
    required double maxRadius,
  }) {
    EnemyComponent? best;
    var bestDistSq = maxRadius * maxRadius;
    for (final enemy in _activeEnemies) {
      if (!enemy.isMounted || enemy.isDead || enemy.enemyId == excludeId) {
        continue;
      }
      final distSq = enemy.position.distanceToSquared(from);
      if (distSq <= bestDistSq) {
        bestDistSq = distSq;
        best = enemy;
      }
    }
    return best;
  }

  void _setSynergyCallout(String message) {
    if (_isDisposed) {
      return;
    }
    latestSynergyCallout.value = message;
    _calloutClearTimer = 2.0;
  }

  /// Spawns an enemy of [archetype] into [world] and tracks it in [activeEnemies].
  EnemyComponent spawnEnemy({
    required EnemyArchetype archetype,
    double? x,
    double? y,
    double hpMultiplier = 1.0,
    double? damageMultiplier,
    bool isMutated = false,
    BehavioralMutationId? behavioralMutation,
  }) {
    final stats = EnemyArchetypeCatalog.statsFor(archetype);
    final spawnX = (x ?? ArenaConstants.centerX).clamp(
      ArenaConstants.spawnMinX,
      ArenaConstants.spawnMaxX,
    );
    final spawnY = y ?? ArenaConstants.spawnY;
    final enemy = EnemyComponent(
      enemyId: 'enemy_${++_enemySequence}',
      stats: stats,
      maxHp: stats.baseHp * hpMultiplier,
      damageMultiplier:
          damageMultiplier ??
          StageCatalog.stageFor(stageNumber).damageMultiplier,
      startPosition: Vector2(spawnX, spawnY),
      isMutated: isMutated,
      behavioralMutation:
          behavioralMutation ?? hiveEngine.activeBehavioralMutation,
    );
    _activeEnemies.add(enemy);
    _invalidateTargetCache();
    world.add(enemy);
    return enemy;
  }

  void _invalidateTargetCache() {
    _targetCacheValid = false;
    _cachedTarget = null;
  }

  /// Jams the highest-level equipped turret for [seconds] (EMP Disruptor).
  void jamHighestLevelTurret(double seconds) {
    if (_equippedTurrets.isEmpty || seconds <= 0) {
      return;
    }
    TurretComponent? target;
    for (final turret in _equippedTurrets.values) {
      if (target == null || turret.level > target.level) {
        target = turret;
      }
    }
    target?.jam(seconds);
  }

  /// Suppresses Fortress Dome shield regeneration for [seconds].
  void suppressDomeShieldRegen(double seconds) {
    runStateNotifier.value = runState.suppressShieldRegen(seconds);
  }

  /// Inflicts [amount] direct ranged damage onto the Fortress Dome.
  void applyDirectDomeDamage(double amount) {
    if (_isDisposed || !amount.isFinite || amount <= 0) {
      return;
    }
    telemetryTracker.recordDomeDamage(amount);
    runStateNotifier.value = runState.applyDomeDamage(amount);
    if (!runState.godShieldEnabled) {
      triggerCameraShake(intensity: 4.0, durationSeconds: 0.16);
    }
    if (world.isLoaded) {
      world.dome.triggerDamagePulse();
    }
    _emitRunOutcomeIfEnded();
  }

  /// Reveals any cloaked enemies within [radius] of [center].
  int revealCloakedEnemiesNear(Vector2 center, double radius) {
    var revealed = 0;
    for (final enemy in _activeEnemies) {
      if (!enemy.isMounted || enemy.isDead || !enemy.isCloaked) {
        continue;
      }
      final combined = radius + enemy.stats.radius;
      if (enemy.position.distanceToSquared(center) <= combined * combined) {
        enemy.reveal();
        revealed++;
      }
    }
    return revealed;
  }

  /// Resolves the best active [EnemyComponent] using Force Focus and priority.
  EnemyComponent? selectCurrentTarget() {
    if (_activeEnemies.isEmpty) {
      _invalidateTargetCache();
      return null;
    }
    if (_targetCacheValid &&
        _cachedTarget != null &&
        _cachedTarget!.isMounted &&
        !_cachedTarget!.isDead) {
      return _cachedTarget;
    }
    final candidates = <TargetCandidate>[];
    for (final enemy in _activeEnemies) {
      if (enemy.isMounted && !enemy.isDead) {
        candidates.add(enemy.toTargetCandidate());
      }
    }
    final selected = TargetSelector.selectTarget(
      candidates: candidates,
      priority: runState.targetPriority,
      forcedTargetId: runState.forcedTargetEnemyId,
    );
    if (selected == null) {
      _invalidateTargetCache();
      return null;
    }
    for (final enemy in _activeEnemies) {
      if (enemy.enemyId == selected.id) {
        _cachedTarget = enemy;
        _targetCacheValid = true;
        return enemy;
      }
    }
    _invalidateTargetCache();
    return null;
  }

  /// Updates the active [TargetPriority].
  void setTargetPriority(TargetPriority priority) {
    _invalidateTargetCache();
    runStateNotifier.value = runState.setTargetPriority(priority);
  }

  /// Cycles through [TargetPriority] modes in order.
  void cycleTargetPriority() {
    setTargetPriority(runState.targetPriority.next());
  }

  /// Locks Force Focus onto [enemyId], or unlocks if it was already locked.
  void toggleForceFocus(String enemyId) {
    _invalidateTargetCache();
    final nextId = runState.forcedTargetEnemyId == enemyId ? null : enemyId;
    runStateNotifier.value = runState.setForcedTarget(nextId);
  }

  /// Clears any active Force Focus target lock.
  void clearForceFocus() {
    if (runState.forcedTargetEnemyId != null) {
      _invalidateTargetCache();
      runStateNotifier.value = runState.setForcedTarget(null);
    }
  }

  /// Toggles the development-only live performance overlay when debugging.
  void toggleDevPerfOverlay() {
    if (!_isDisposed && kDebugMode) {
      showDevPerfOverlay.value = !showDevPerfOverlay.value;
    }
  }

  /// Sets explicit pause state.
  void setPaused(bool paused) {
    if (_isDisposed) {
      return;
    }
    runStateNotifier.value = runState.setPaused(paused);
  }

  /// Toggles explicit pause state.
  void togglePause() => setPaused(!runState.isPaused);

  /// Toggles simulation speed between `1.0x` and `2.0x`.
  void toggleGameSpeed() {
    runStateNotifier.value = runState.toggleGameSpeed();
  }

  /// Opens a 3-card level-up draft offer (consuming one level-up if ready).
  void openDraftOffer() {
    if (runState.canLevelUp) {
      runStateNotifier.value = runState.consumeLevelUp();
    }
    activeDraftOffer.value = draftEngine.generateOffer(_buildDraftContext());
  }

  /// Applies the draft card at [index] (`0..2`) and resumes combat.
  void selectDraftCard(int index) {
    final offer = activeDraftOffer.value;
    if (offer == null || index < 0 || index >= offer.length) {
      return;
    }

    final card = offer[index];
    switch (card.kind) {
      case DraftCardKind.newTurret:
        if (card.targetSlotIndex != null && card.weaponId != null) {
          equipTurret(
            card.targetSlotIndex!,
            card.weaponId!,
            level: card.nextLevel ?? 1,
          );
          telemetryTracker.recordCardPick(card.weaponId!);
        }
      case DraftCardKind.weaponUpgrade:
        if (card.targetSlotIndex != null && card.weaponId != null) {
          upgradeTurret(card.targetSlotIndex!);
          telemetryTracker.recordCardPick(card.weaponId!);
        }
      case DraftCardKind.guardianAmmo:
        runStateNotifier.value = runState.applyGuardianAmmo(card.element);
      case DraftCardKind.fusionCard:
        if (card.fusionPair != null) {
          activateFusion(card.fusionPair!.first, card.fusionPair!.second);
        }
    }

    activeDraftOffer.value = null;
    if (autoOpenDraftOnLevelUp && runState.canLevelUp) {
      openDraftOffer();
    }
  }

  /// Spends one free reroll to regenerate the 3-card draft offer.
  bool rerollDraftOffer() {
    if (activeDraftOffer.value == null ||
        (!runState.infiniteRerolls && runState.rerollsRemaining <= 0)) {
      return false;
    }
    runStateNotifier.value = runState.decrementReroll();
    activeDraftOffer.value = draftEngine.generateOffer(_buildDraftContext());
    return true;
  }

  /// Triggers Ult 1 (Overdrive Pulse: 2x fire rate for 5s).
  bool triggerOverdrivePulse() {
    if (isSimulationPaused || !runState.overdriveUlt.isReady) {
      return false;
    }
    runStateNotifier.value = runState.triggerOverdriveUlt();
    world.add(
      ShockwaveRingComponent(
        center: Vector2(ArenaConstants.guardianX, ArenaConstants.guardianY),
        color: const Color(0xFF38BDF8),
        startRadius: 16.0,
        endRadius: 96.0,
        durationSeconds: 0.35,
      ),
    );
    _setSynergyCallout('OVERDRIVE PULSE!');
    return true;
  }

  /// Triggers Ult 2 (Orbital Shield Repair + EMP Sweep across arena).
  bool triggerOrbitalSweep() {
    if (isSimulationPaused || !runState.orbitalUlt.isReady) {
      return false;
    }
    runStateNotifier.value = runState.triggerOrbitalUlt();
    world.add(
      ShockwaveRingComponent(
        center: Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY),
        color: const Color(0xFF34D399),
        startRadius: 24.0,
        endRadius: 360.0,
        durationSeconds: 0.45,
        strokeWidth: 4.0,
      ),
    );

    for (final enemy in List<EnemyComponent>.of(_activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      enemy.reveal();
      enemy.applyKnockback(20.0);
      enemy.applyHit(
        DamageRequest(
          targetEnemyId: enemy.enemyId,
          baseDamage: 36.0,
          element: ElementType.electric,
          appliedStatusTag: StatusTag.shocked,
          statusDurationSeconds: 3.0,
          targetX: enemy.position.x,
          targetY: enemy.position.y,
        ),
      );
    }

    _setSynergyCallout('ORBITAL EMP REPAIR!');
    return true;
  }

  DraftContext _buildDraftContext() {
    return DraftContext(
      equippedSlots: <int, ({WeaponId weaponId, int level})>{
        for (final entry in _equippedTurrets.entries)
          entry.key: (
            weaponId: entry.value.definition.id,
            level: entry.value.level,
          ),
      },
      activeFusions: activeFusions,
      guardianElement: runState.guardianElement,
      activeDamageMutations: hiveEngine.activeDamageMutations,
      activeBehavioralMutation: hiveEngine.activeBehavioralMutation,
      remainingRerolls: runState.rerollsRemaining,
      unlockedWeapons: runModifiers.unlockedWeapons,
    );
  }

  /// Ensures a removed enemy leaves zero stale tracking or cooldown entries.
  void unregisterEnemy(EnemyComponent enemy) {
    _activeEnemies.remove(enemy);
    _invalidateTargetCache();
    reactionEngine.clearEnemy(enemy.enemyId);
  }

  /// Handles an enemy killed by Guardian/turret damage.
  void onEnemyDefeated(EnemyComponent enemy) {
    if (_isDisposed || !_activeEnemies.remove(enemy)) {
      return;
    }
    _invalidateTargetCache();
    reactionEngine.clearEnemy(enemy.enemyId);
    telemetryTracker.recordKill(
      y: enemy.position.y,
      wasFocused: runState.forcedTargetEnemyId == enemy.enemyId,
      hadControlTag:
          enemy.statuses.hasTag(StatusTag.pulled) ||
          enemy.statuses.hasTag(StatusTag.burning) ||
          enemy.statuses.hasTag(StatusTag.marked),
    );
    final stage = StageCatalog.stageFor(stageNumber);
    final scaledScrap =
        (enemy.stats.scrapReward *
                stage.scrapMultiplier *
                runModifiers.scrapEarnedMultiplier)
            .round();
    final isMiniBoss = enemy.stats.archetype == EnemyArchetype.miniBoss;
    final isStageBoss = enemy.stats.archetype == EnemyArchetype.stageBoss;
    if (isMiniBoss || isStageBoss) {
      triggerCameraShake(intensity: 6.5, durationSeconds: 0.24);
    }
    final blueprints = isStageBoss ? 2 : (isMiniBoss ? 1 : 0);
    final nextState = runState.recordEnemyKill(
      enemyId: enemy.enemyId,
      xp: enemy.stats.xpReward,
      scrap: scaledScrap,
      blueprints: blueprints,
      isMiniBoss: isMiniBoss,
      isStageBoss: isStageBoss,
      healOnBossKill: runModifiers.hasBossKillHealChip,
    );
    runStateNotifier.value = nextState;

    if (autoOpenDraftOnLevelUp &&
        nextState.canLevelUp &&
        activeDraftOffer.value == null) {
      openDraftOffer();
    }
  }

  /// Handles an enemy colliding with the Fortress Dome arc.
  void onEnemyReachedDome(EnemyComponent enemy) {
    if (_isDisposed || !_activeEnemies.remove(enemy)) {
      return;
    }
    _invalidateTargetCache();
    reactionEngine.clearEnemy(enemy.enemyId);
    final domeDmg = enemy.scaledDomeDamage;
    telemetryTracker.recordDomeDamage(domeDmg);
    var nextState = runState;
    if (nextState.forcedTargetEnemyId == enemy.enemyId) {
      nextState = nextState.setForcedTarget(null);
    }
    nextState = nextState.applyDomeDamage(domeDmg);
    runStateNotifier.value = nextState;

    if (!runState.godShieldEnabled) {
      triggerCameraShake(intensity: 4.5, durationSeconds: 0.18);
    }
    if (world.isLoaded) {
      world.dome.triggerDamagePulse();
    }
    _emitRunOutcomeIfEnded();
  }

  void _emitRunOutcomeIfEnded() {
    if (_isDisposed ||
        _runOutcomeEmitted ||
        runState.status == RunStatus.active) {
      return;
    }
    _runOutcomeEmitted = true;
    final outcome = ProgressionEconomy.buildRunOutcome(
      stageNumber: stageNumber,
      isVictory: runState.status == RunStatus.victory,
      waveReached: runState.currentWave,
      enemiesDefeated: runState.enemiesDefeated,
      runScrapEarned: runState.scrapEarned,
      runBlueprintsEarned: runState.blueprintsEarned,
      runDiscoveredFusions: discoveryTracker.discoveredPairs,
      previouslyDiscoveredFusions: _initialDiscoveredFusions,
      telemetrySnapshot: telemetryTracker.snapshot(),
      triggeredDamageMutations: hiveEngine.activeDamageMutations,
      triggeredBehavioralMutation: hiveEngine.activeBehavioralMutation,
      runDurationSeconds: _combatElapsedSeconds,
      reactionTriggers: reactionEngine.totalTriggers,
      fusionActivations: payloadDispatcher.totalActivations,
      damageMitigatedByMutations:
          hiveEngine.effectivenessMetrics.damageMitigated,
      weaknessBonusDamage: hiveEngine.effectivenessMetrics.weaknessBonusDamage,
      equippedWeapons: _equippedTurrets.values
          .map((turret) => turret.definition.id)
          .toSet(),
      dailyChallengeDateKey: dailyChallengeDateKey,
    );
    latestRunOutcome.value = outcome;
    onRunFinished?.call(outcome);
  }

  /// Resets the current run back to Wave 1 with full dome HP and Shield.
  void restartRun() {
    if (_isDisposed) {
      return;
    }
    for (final enemy in List<EnemyComponent>.of(_activeEnemies)) {
      enemy.removeFromParent();
    }
    _activeEnemies.clear();
    _invalidateTargetCache();

    for (final child in world.children.toList()) {
      if (child is GuardianProjectileComponent ||
          child is WeaponProjectileComponent ||
          child is HazardZoneComponent ||
          child is BeamPolylineVfxComponent ||
          child is ShockwaveRingComponent ||
          child is SparkParticleComponent ||
          child is FloatingCalloutComponent) {
        child.removeFromParent();
      }
    }

    if (world.isLoaded) {
      world.guardian.reset();
      world.dome.reset();
    }

    _enemySequence = 0;
    _activeHitDepth = 0;
    _combatElapsedSeconds = 0.0;
    _calloutClearTimer = 0.0;
    _shakeTimeRemaining = 0.0;
    _shakeIntensity = 0.0;
    _vfxRandom = math.Random((_randomSeed ?? 0) + 97);
    camera.viewfinder.position = Vector2.zero();
    _runOutcomeEmitted = false;
    latestRunOutcome.value = null;
    godShieldNotifier.value = false;
    activeDraftOffer.value = null;
    reactionEngine.reset();
    telemetryTracker.reset();
    hiveEngine.reset();
    hiveScanNotifier.value = hiveEngine.scanState;
    payloadDispatcher.clearFusions();
    performanceMonitor.reset();
    damageResolver = _createDamageResolver();
    draftEngine = CardDraftEngine(
      random: _randomSeed == null ? null : math.Random(_randomSeed + 31),
    );
    latestSynergyCallout.value = null;

    for (final slot in _equippedTurrets.keys.toList()) {
      removeTurret(slot);
    }
    for (final entry in initialLoadout.entries) {
      equipTurret(entry.key, entry.value.weaponId, level: entry.value.level);
    }
    if (initialLoadout.isEmpty && runModifiers.hasTurretStartChip) {
      equipTurret(1, runModifiers.starterTurretWeapon, level: 1);
    }
    if (initialLoadout.isNotEmpty) {
      activateAllEligibleFusions();
    }

    _stageDirector = StageDirector(
      waves:
          customWaves ??
          StageWaveCatalog.buildStageWaves(
            stageNumber: stageNumber,
            swarmConfig: swarmConfigNotifier.value,
          ),
      seed: _randomSeed,
      waveBuilder: customWaves == null
          ? (cfg) => StageWaveCatalog.buildStageWaves(
              stageNumber: stageNumber,
              swarmConfig: cfg,
            )
          : null,
    );
    if (initialDamageMutation != null) {
      hiveEngine.applyDamageMutation(initialDamageMutation!);
      hiveScanNotifier.value = hiveEngine.scanState;
    }
    runStateNotifier.value = RunState.initial(
      stageNumber: stageNumber,
      domeMaxHp: runModifiers.domeMaxHp,
      domeMaxShield: runModifiers.domeMaxShield,
      shieldRegenPerSecond: runModifiers.shieldRegenPerSecond,
      totalWaves: customWaves?.length ?? StageWaveCatalog.totalWaves,
      startingRerolls: runModifiers.startingRerolls,
      infiniteRerolls: runModifiers.infiniteRerolls,
      baseGuardianDamageMultiplier: runModifiers.baseGuardianDamageMultiplier,
    );
  }

  @override
  void update(double dt) {
    if (_isDisposed || !dt.isFinite || dt < 0) {
      return;
    }
    if (isSimulationPaused) {
      camera.viewfinder.position = Vector2.zero();
      super.update(0.0);
      return;
    }

    _invalidateTargetCache();

    if (_shakeTimeRemaining > 0) {
      _shakeTimeRemaining = math.max(0.0, _shakeTimeRemaining - dt);
      if (_shakeTimeRemaining <= 0) {
        _shakeIntensity = 0.0;
        camera.viewfinder.position = Vector2.zero();
      } else {
        final offsetX = (_vfxRandom.nextDouble() * 2 - 1) * _shakeIntensity;
        final offsetY = (_vfxRandom.nextDouble() * 2 - 1) * _shakeIntensity;
        camera.viewfinder.position = Vector2(offsetX, offsetY);
      }
    }

    final scaledDt = dt * runState.gameSpeedMultiplier;
    super.update(scaledDt);

    // Re-check paused/terminal state after component ticks so a Wave-15 defeat
    // or newly opened level-up draft is never overridden later in the same tick.
    if (_isDisposed || isSimulationPaused) {
      camera.viewfinder.position = Vector2.zero();
      return;
    }

    if (_calloutClearTimer > 0) {
      _calloutClearTimer -= scaledDt;
      if (_calloutClearTimer <= 0) {
        _calloutClearTimer = 0.0;
        latestSynergyCallout.value = null;
      }
    }

    _combatElapsedSeconds += scaledDt;
    var nextState = runState
        .tickShieldRegen(scaledDt)
        .tickUltimates(scaledDt * runModifiers.ultimateChargeRateMultiplier);

    if (autoStartWaves) {
      final previousWave = nextState.currentWave;
      final spawns = _stageDirector.update(
        scaledDt,
        activeEnemyCount: _activeEnemies.length,
      );
      for (final instruction in spawns) {
        if (_activeEnemies.length >= maxActiveEnemies) {
          break;
        }
        final spawnX =
            ArenaConstants.spawnMinX +
            instruction.normalizedX *
                (ArenaConstants.spawnMaxX - ArenaConstants.spawnMinX);
        spawnEnemy(
          archetype: instruction.archetype,
          x: spawnX,
          hpMultiplier: instruction.hpMultiplier,
          damageMultiplier: instruction.damageMultiplier,
        );
      }
      nextState = nextState.advanceWave(_stageDirector.currentWaveNumber);
      if (nextState.currentWave > previousWave) {
        hiveScanNotifier.value = hiveEngine.onWaveStarted(
          nextState.currentWave,
          telemetryTracker,
        );
      }
      if (_stageDirector.isStageCompleted && _activeEnemies.isEmpty) {
        nextState = nextState.markVictory();
      }
    }

    runStateNotifier.value = nextState;
    _emitRunOutcomeIfEnded();

    if (performanceMonitor.isEnabled) {
      performanceMonitor.sampleFrame(
        dt: dt,
        activeEnemies: _activeEnemies.length,
        activeProjectiles: projectilePool.activeCount,
        activeParticles: particlePool.activeCount,
        activeCallouts: floatingCalloutPool.activeCount,
        projectilePoolHitRate: projectilePool.hitRate,
        particlePoolHitRate: particlePool.hitRate,
        recentChains: payloadDispatcher.recentChainLog,
        mutationSummary: hiveEngine.debugSummary(),
      );
    }
  }

  @override
  void onRemove() {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    super.onRemove();
    _activeEnemies.clear();
    _invalidateTargetCache();
    _equippedTurrets.clear();
    projectilePool.clear();
    particlePool.clear();
    floatingCalloutPool.clear();
    performanceMonitor.dispose();
    showDevPerfOverlay.dispose();
    swarmConfigNotifier.dispose();
    floatingCalloutsEnabled.dispose();
    reducedVfxEnabled.dispose();
    latestRunOutcome.dispose();
    activeDraftOffer.dispose();
    hiveScanNotifier.dispose();
    latestSynergyCallout.dispose();
    loadoutRevision.dispose();
    godShieldNotifier.dispose();
    runStateNotifier.dispose();
  }
}
