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
import '../domain/combat/ultimate_skill.dart';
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
import 'entities/salvage_drone_component.dart';
import 'feedback/feedback_service.dart';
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
    bool soundEnabled = true,
    bool hapticsEnabled = true,
    GameFeedbackService? feedbackService,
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
       soundEnabledNotifier = ValueNotifier<bool>(soundEnabled),
       hapticsEnabledNotifier = ValueNotifier<bool>(hapticsEnabled),
       feedbackService =
           feedbackService ??
           PlatformGameFeedbackService(
             soundEnabled: soundEnabled,
             hapticsEnabled: hapticsEnabled,
             randomSeed: randomSeed,
           ),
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

  /// Whether procedural combat and UI sound effects are enabled.
  final ValueNotifier<bool> soundEnabledNotifier;

  /// Whether tactile haptic feedback is enabled.
  final ValueNotifier<bool> hapticsEnabledNotifier;

  /// Procedural audio and haptic feedback service.
  final GameFeedbackService feedbackService;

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

  /// Ultimate queued via the 0.35s input buffer, or `null` when none buffered.
  final ValueNotifier<UltimateId?> bufferedUltimateNotifier =
      ValueNotifier<UltimateId?>(null);

  /// Development-only combat and frame telemetry monitor (disabled in release).
  late final PerformanceMonitor performanceMonitor;

  /// Whether the development-only live performance overlay is visible.
  final ValueNotifier<bool> showDevPerfOverlay = ValueNotifier<bool>(false);

  late StageDirector _stageDirector;
  final List<EnemyComponent> _activeEnemies = <EnemyComponent>[];
  final Map<int, TurretComponent> _equippedTurrets = <int, TurretComponent>{};
  final Set<String> _weaknessMarkedKillIds = <String>{};
  EnemyComponent? _cachedTarget;
  bool _targetCacheValid = false;
  math.Random _vfxRandom;
  int _enemySequence = 0;
  int _activeHitDepth = 0;
  double _combatElapsedSeconds = 0.0;
  double _calloutClearTimer = 0.0;
  double _shakeTimeRemaining = 0.0;
  double _shakeIntensity = 0.0;
  double _hitStopRemaining = 0.0;
  double _hitStopCooldown = 0.0;
  double _ultBufferRemaining = 0.0;
  bool _isBootstrappingLoadout = false;
  bool _isLoadedOnce = false;
  bool _isDisposed = false;

  /// Whether the simulation is currently paused for a brief hit-stop impact.
  bool get isInHitStop => _hitStopRemaining > 0.0;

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

  /// Triggers brief micro hit-stop freeze frames for heavy impacts.
  ///
  /// Automatically disabled in [reducedVfxEnabled] mode and bounded to `75ms`
  /// with a cooldown guard so rapid reaction chains never stutter combat.
  void triggerHitStop(double durationSeconds, {bool ignoreCooldown = false}) {
    if (reducedVfxEnabled.value ||
        !durationSeconds.isFinite ||
        durationSeconds <= 0) {
      return;
    }
    if (!ignoreCooldown && _hitStopCooldown > 0.0) {
      return;
    }
    final clamped = durationSeconds.clamp(0.0, 0.075);
    _hitStopRemaining = math.max(_hitStopRemaining, clamped);
    if (!ignoreCooldown) {
      _hitStopCooldown = 0.45;
    }
  }

  /// Triggers a translucent decaying radial screen vignette flash in [world].
  void triggerScreenFlash(
    Color color, {
    double intensity = 0.24,
    double durationSeconds = 0.22,
  }) {
    if (_isDisposed || reducedVfxEnabled.value || !world.isLoaded) {
      return;
    }
    world.screenFlash.trigger(
      color: color,
      intensity: intensity,
      durationSeconds: durationSeconds,
    );
  }

  /// Spawns an archetype-scaled explosion ring, spark burst, and scrap glints
  /// when [enemy] is destroyed.
  void spawnEnemyDeathVfx(EnemyComponent enemy) {
    if (_isDisposed || !world.isLoaded) {
      return;
    }
    final origin = enemy.position.clone();
    final accent = enemy.archetypeAccentColor;
    final reduced = reducedVfxEnabled.value;
    final isStageBoss = enemy.stats.archetype == EnemyArchetype.stageBoss;
    final isMiniBoss = enemy.stats.archetype == EnemyArchetype.miniBoss;

    world.add(
      ShockwaveRingComponent(
        center: origin,
        color: isStageBoss
            ? const Color(0xFF34D399)
            : (isMiniBoss ? const Color(0xFFFFD166) : accent),
        startRadius: math.max(5.0, enemy.stats.radius * 0.45),
        endRadius: isStageBoss
            ? 128.0
            : (isMiniBoss ? 86.0 : enemy.stats.radius * 2.25),
        durationSeconds: isStageBoss ? 0.42 : (isMiniBoss ? 0.34 : 0.22),
        strokeWidth: isStageBoss ? 4.4 : (isMiniBoss ? 3.4 : 2.2),
      ),
    );
    if ((isMiniBoss || isStageBoss) && !reduced) {
      world.add(
        ShockwaveRingComponent(
          center: origin,
          color: const Color(0xFFFFFFFF),
          startRadius: 8.0,
          endRadius: isStageBoss ? 88.0 : 54.0,
          durationSeconds: 0.26,
          strokeWidth: 2.4,
        ),
      );
    }

    final sparkCount = switch (enemy.stats.archetype) {
      EnemyArchetype.swarmer => reduced ? 2 : 6,
      EnemyArchetype.flanker => reduced ? 2 : 8,
      EnemyArchetype.bruiser => reduced ? 3 : 10,
      EnemyArchetype.miniBoss => reduced ? 5 : 18,
      EnemyArchetype.stageBoss => reduced ? 7 : 26,
    };
    particlePool.spawnBurst(
      world,
      origin: origin,
      color: accent,
      count: sparkCount,
      speed: isStageBoss ? 195.0 : (isMiniBoss ? 160.0 : 118.0),
      radius: isStageBoss ? 3.8 : (isMiniBoss ? 3.2 : 2.5),
    );

    if (!reduced) {
      final glintCount = isStageBoss ? 7 : (isMiniBoss ? 4 : 1);
      particlePool.spawnScrapGlint(world, origin: origin, count: glintCount);
    }
  }

  /// Spawns a celebratory ring and spark burst at dome turret socket [slotIndex].
  void spawnTurretSocketBurst(
    int slotIndex,
    Color color, {
    bool isGold = false,
  }) {
    if (_isDisposed || !world.isLoaded || slotIndex < 0 || slotIndex > 3) {
      return;
    }
    final slot = ArenaConstants.turretSlotPosition(slotIndex);
    final origin = Vector2(slot.x, slot.y);
    final ringColor = isGold ? const Color(0xFFFFD166) : color;
    world.add(
      ShockwaveRingComponent(
        center: origin,
        color: ringColor,
        startRadius: 10.0,
        endRadius: isGold ? 54.0 : 38.0,
        durationSeconds: isGold ? 0.32 : 0.24,
        strokeWidth: isGold ? 3.2 : 2.2,
      ),
    );
    particlePool.spawnBurst(
      world,
      origin: origin,
      color: ringColor,
      count: reducedVfxEnabled.value ? 2 : (isGold ? 10 : 6),
      speed: isGold ? 120.0 : 90.0,
      radius: isGold ? 2.8 : 2.2,
    );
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
      _hitStopRemaining = 0.0;
      camera.viewfinder.position = Vector2.zero();
      if (world.isLoaded) {
        world.screenFlash.reset();
      }
    }
  }

  /// Toggles procedural combat and UI sound effects.
  void toggleSound() => setSoundEnabled(!soundEnabledNotifier.value);

  /// Updates whether procedural combat and UI sound effects are active.
  void setSoundEnabled(bool enabled) {
    soundEnabledNotifier.value = enabled;
    feedbackService.soundEnabled = enabled;
  }

  /// Toggles tactile haptic feedback.
  void toggleHaptics() => setHapticsEnabled(!hapticsEnabledNotifier.value);

  /// Updates whether tactile haptic feedback is active.
  void setHapticsEnabled(bool enabled) {
    hapticsEnabledNotifier.value = enabled;
    feedbackService.hapticsEnabled = enabled;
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

  /// Whether all enemies scheduled for the active wave have finished spawning.
  bool get isWaveSpawningComplete => _stageDirector.isWaveSpawningComplete;

  /// Whether the commander can immediately trigger the next wave early.
  bool get canCallNextWaveEarly =>
      !_isDisposed &&
      autoStartWaves &&
      !isSimulationPaused &&
      _stageDirector.canCallNextWaveEarly;

  /// Immediately summons the next wave without waiting for active foes to fall,
  /// granting a risk-reward Vanguard Bounty (bonus Scrap, Ult CDR, streak refresh).
  bool callNextWaveEarly() {
    if (!canCallNextWaveEarly || !_stageDirector.callNextWaveEarly()) {
      return false;
    }
    final nextWave = _stageDirector.currentWaveNumber;
    final activeHostiles = _activeEnemies
        .where((e) => !e.isSalvageDrone)
        .length;
    final stage = StageCatalog.stageFor(stageNumber);
    final bountyScrap =
        ((8 + activeHostiles * 2) *
                stage.scrapMultiplier *
                runModifiers.scrapEarnedMultiplier)
            .round();

    runStateNotifier.value = runState
        .advanceWave(nextWave)
        .grantBonusScrap(bountyScrap)
        .reduceUltimateCooldowns(2.5)
        .extendComboStreak();
    hiveScanNotifier.value = hiveEngine.onWaveStarted(
      nextWave,
      telemetryTracker,
    );
    _maybeSpawnSalvageDroneForWave(nextWave);
    _setSynergyCallout('WAVE $nextWave • +$bountyScrap VANGUARD BOUNTY!');
    if (floatingCalloutsEnabled.value && world.isLoaded) {
      floatingCalloutPool.spawnCallout(
        world,
        text: '+$bountyScrap SCRAP!',
        origin: Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY - 26.0),
        color: const Color(0xFFFFD166),
        fontSize: 13.0,
        durationSeconds: 0.85,
        popScale: 1.40,
      );
    }
    triggerScreenFlash(
      const Color(0xFF34D399),
      intensity: 0.16,
      durationSeconds: 0.20,
    );
    feedbackService.playSfx(GameSfxKind.waveIncoming);
    feedbackService.playHaptic(GameHapticKind.light);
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
    _isBootstrappingLoadout = true;
    try {
      for (final entry in initialLoadout.entries) {
        equipTurret(entry.key, entry.value.weaponId, level: entry.value.level);
      }
      if (initialLoadout.isEmpty && runModifiers.hasTurretStartChip) {
        equipTurret(1, runModifiers.starterTurretWeapon, level: 1);
      }
      if (initialLoadout.isNotEmpty) {
        activateAllEligibleFusions();
      }
    } finally {
      _isBootstrappingLoadout = false;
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
    final accent = colorForElement(definition.element);
    final existing = _equippedTurrets[slotIndex];
    if (existing != null) {
      existing.setWeapon(definition, level: level);
      loadoutRevision.value++;
      if (!_isBootstrappingLoadout) {
        spawnTurretSocketBurst(slotIndex, accent);
        feedbackService.playSfx(GameSfxKind.turretUpgrade);
        feedbackService.playHaptic(GameHapticKind.light);
      }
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
    if (!_isBootstrappingLoadout) {
      spawnTurretSocketBurst(slotIndex, accent);
      feedbackService.playSfx(GameSfxKind.turretUpgrade);
      feedbackService.playHaptic(GameHapticKind.light);
    }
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
    if (!_isBootstrappingLoadout) {
      spawnTurretSocketBurst(
        slotIndex,
        colorForElement(turret.definition.element),
        isGold: turret.level >= 2,
      );
      feedbackService.playSfx(
        GameSfxKind.turretUpgrade,
        pitchScale: 0.95 + turret.level * 0.05,
      );
      feedbackService.playHaptic(GameHapticKind.light);
    }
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
      if (!_isBootstrappingLoadout) {
        for (final entry in _equippedTurrets.entries) {
          final id = entry.value.definition.id;
          if (id == a || id == b) {
            spawnTurretSocketBurst(
              entry.key,
              const Color(0xFFFFD166),
              isGold: true,
            );
          }
        }
        triggerScreenFlash(
          const Color(0xFFFFD166),
          intensity: 0.22,
          durationSeconds: 0.28,
        );
        triggerHitStop(0.025);
        feedbackService.playSfx(GameSfxKind.fusionUnlock);
        feedbackService.playHaptic(GameHapticKind.medium);
      }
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
        bonusCritChance: runState.comboStreak.critChanceBonus,
      );
      performanceMonitor.recordHit();

      if (hit.isWeaknessHit && hit.isKill) {
        _weaknessMarkedKillIds.add(enemy.enemyId);
      }

      if (hit.finalDamage > 0) {
        telemetryTracker.recordDamage(hit.element, hit.finalDamage);
        if (!request.isReactionDamage) {
          final impactColor = hit.isSuperCrit
              ? const Color(0xFFFF5E84)
              : (hit.isWeaknessHit
                    ? const Color(0xFF34D399)
                    : (hit.isResistedHit
                          ? const Color(0xFF94A3B8)
                          : colorForElement(hit.element)));
          particlePool.spawnBurst(
            world,
            origin: Vector2(hit.targetX, hit.targetY),
            color: hit.isSuperCrit
                ? const Color(0xFFFFD166)
                : (hit.isCrit ? const Color(0xFFFFD166) : impactColor),
            count: reducedVfxEnabled.value
                ? 1
                : (hit.isSuperCrit
                      ? 8
                      : (hit.isCrit ? 5 : (hit.isWeaknessHit ? 4 : 2))),
            speed: hit.isSuperCrit
                ? 160.0
                : (hit.isCrit ? 132.0 : (hit.isWeaknessHit ? 105.0 : 80.0)),
            radius: hit.isSuperCrit ? 3.3 : (hit.isCrit ? 2.8 : 1.9),
          );
          if (hit.isSuperCrit) {
            triggerHitStop(0.022);
            triggerCameraShake(intensity: 3.4, durationSeconds: 0.12);
            feedbackService.playSfx(GameSfxKind.critHit, pitchScale: 1.24);
            feedbackService.playHaptic(GameHapticKind.medium);
          } else if (hit.isCrit) {
            feedbackService.playSfx(GameSfxKind.critHit);
            feedbackService.playHaptic(GameHapticKind.light);
            if (enemy.stats.isBoss) {
              triggerCameraShake(intensity: 3.0, durationSeconds: 0.11);
            }
          } else if (hit.isWeaknessHit) {
            feedbackService.playSfx(GameSfxKind.weaknessHit);
          } else if (hit.isResistedHit) {
            feedbackService.playSfx(GameSfxKind.resistedHit, volume: 0.72);
          } else {
            feedbackService.playSfx(GameSfxKind.hitTick, volume: 0.65);
          }

          final shouldShowCallout =
              floatingCalloutsEnabled.value &&
              hit.finalDamage >= 1.0 &&
              (hit.isSuperCrit ||
                  hit.isCrit ||
                  hit.isWeaknessHit ||
                  hit.isKill ||
                  enemy.stats.isBoss ||
                  (hit.isResistedHit && hit.rawDamage >= 12.0));
          if (shouldShowCallout) {
            final suffix = hit.isSuperCrit
                ? '★★'
                : (hit.isCrit
                      ? (hit.isWeaknessHit ? '▲!' : '!')
                      : (hit.isWeaknessHit ? '▲' : ''));
            final calloutColor = hit.isSuperCrit
                ? const Color(0xFFFF8FAB)
                : (hit.isCrit
                      ? const Color(0xFFFFD166)
                      : (hit.isWeaknessHit
                            ? const Color(0xFF34D399)
                            : (hit.isResistedHit
                                  ? const Color(0xFF94A3B8)
                                  : impactColor)));
            final fontSize = hit.isSuperCrit
                ? 15.0
                : (hit.isCrit
                      ? 13.5
                      : (hit.isWeaknessHit
                            ? 12.2
                            : (hit.isResistedHit ? 9.2 : 10.8)));
            final popScale = hit.isSuperCrit
                ? 1.56
                : (hit.isCrit
                      ? 1.44
                      : (hit.isWeaknessHit
                            ? 1.34
                            : (hit.isResistedHit ? 1.08 : 1.24)));
            floatingCalloutPool.spawnCallout(
              world,
              text: '${hit.finalDamage.round()}$suffix',
              origin: Vector2(
                hit.targetX + (_vfxRandom.nextDouble() - 0.5) * 14.0,
                hit.targetY - 12.0,
              ),
              color: calloutColor,
              fontSize: fontSize,
              popScale: popScale,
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
    runStateNotifier.value = runState.extendComboStreak(1.5);
    triggerCameraShake(intensity: 3.6, durationSeconds: 0.14);
    triggerHitStop(0.020);
    feedbackService.playSfx(GameSfxKind.elementReaction);
    feedbackService.playHaptic(GameHapticKind.light);

    final origin = Vector2(reaction.x, reaction.y);
    final accent = colorForElement(reaction.spec.elementB);
    if (floatingCalloutsEnabled.value) {
      floatingCalloutPool.spawnCallout(
        world,
        text: reaction.spec.displayName.toUpperCase(),
        origin: Vector2(origin.x, origin.y - 18.0),
        color: accent,
        fontSize: 12.0,
        durationSeconds: 0.72,
        popScale: 1.36,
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
      count: reducedVfxEnabled.value ? 1 : 8,
      speed: 145.0,
    );

    if (reaction.spec.knockback > 0 && !primaryEnemy.isDead) {
      primaryEnemy.applyKnockback(reaction.spec.knockback);
    }

    final spreadStatus =
        runModifiers.hasReactionSpreadChip &&
        (hit.isKill || primaryEnemy.isDead);
    final spreadRadius = spreadStatus
        ? math.max(reaction.spec.aoeRadius, 92.0)
        : reaction.spec.aoeRadius;
    final radiusSq = spreadRadius * spreadRadius;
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
        if (spreadStatus) {
          other.statuses.apply(
            ActiveStatusEffect(
              tag: defaultStatusTagFor(reaction.spec.elementB),
              remainingSeconds: 3.0,
              potency: 1.1,
            ),
          );
        }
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
    feedbackService.playSfx(GameSfxKind.fusionTrigger, volume: 0.78);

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

  /// Spawns a rare Golden Salvage Drone that weaves across the upper arena.
  SalvageDroneComponent spawnSalvageDrone({double? x, double? y}) {
    final fromLeft = _vfxRandom.nextBool();
    final spawnX = (x ?? (fromLeft ? 54.0 : ArenaConstants.worldWidth - 54.0))
        .clamp(40.0, ArenaConstants.worldWidth - 40.0);
    final spawnY = (y ?? (142.0 + _vfxRandom.nextDouble() * 68.0)).clamp(
      125.0,
      235.0,
    );
    final droneHp = 65.0 + stageNumber * 12.0 + runState.currentWave * 5.0;
    final drone = SalvageDroneComponent(
      enemyId: 'salvage_${++_enemySequence}',
      maxHp: droneHp,
      startPosition: Vector2(spawnX, spawnY),
    );
    _activeEnemies.add(drone);
    _invalidateTargetCache();
    world.add(drone);
    _setSynergyCallout('GOLDEN SALVAGE DRONE!');
    feedbackService.playSfx(GameSfxKind.levelUp, pitchScale: 1.24);
    feedbackService.playHaptic(GameHapticKind.light);
    return drone;
  }

  void _maybeSpawnSalvageDroneForWave(int waveNumber) {
    if (waveNumber < 2 || waveNumber > 14) {
      return;
    }
    if (_activeEnemies.any((enemy) => enemy.isSalvageDrone)) {
      return;
    }
    if (_vfxRandom.nextDouble() < 0.15) {
      spawnSalvageDrone();
    }
  }

  void _invalidateTargetCache() {
    _targetCacheValid = false;
    _cachedTarget = null;
  }

  /// Jams the highest-level equipped non-immune turret for [seconds] (EMP Disruptor).
  void jamHighestLevelTurret(double seconds) {
    if (_equippedTurrets.isEmpty || seconds <= 0) {
      return;
    }
    TurretComponent? target;
    for (final turret in _equippedTurrets.values) {
      if (!turret.canBeJammed) {
        continue;
      }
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
    _applyDomeDamageInternal(amount, shakeIntensity: 4.0, shakeDuration: 0.16);
  }

  void _applyDomeDamageInternal(
    double amount, {
    required double shakeIntensity,
    required double shakeDuration,
    String? clearFocusEnemyId,
    bool allowShieldGate = true,
  }) {
    telemetryTracker.recordDomeDamage(amount);
    final prevState = runState;
    final prevHp = prevState.domeHp;
    final prevShield = prevState.domeShield;
    var workingState = prevState;
    if (clearFocusEnemyId != null &&
        workingState.forcedTargetEnemyId == clearFocusEnemyId) {
      workingState = workingState.setForcedTarget(null);
    }
    var nextState = workingState.applyDomeDamage(
      amount,
      allowShieldGate: allowShieldGate,
      protectStreakOnHullHit: runModifiers.hasFortressBastion,
    );

    final absorbedByShieldGate =
        allowShieldGate &&
        prevState.isShieldGateActive &&
        !prevState.godShieldEnabled &&
        nextState.domeHp == prevHp &&
        nextState.domeShield == prevShield;
    if (absorbedByShieldGate) {
      runStateNotifier.value = nextState;
      if (world.isLoaded) {
        world.add(
          ShockwaveRingComponent(
            center: Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY),
            color: const Color(0xFF7DD3FC),
            startRadius: 24.0,
            endRadius: 95.0,
            durationSeconds: 0.20,
            strokeWidth: 2.6,
          ),
        );
      }
      feedbackService.playSfx(GameSfxKind.domeShieldHit, pitchScale: 1.32);
      return;
    }

    final shieldShattered = prevShield > 0.0 && nextState.domeShield <= 0.0;
    final hullDamaged = nextState.domeHp < prevHp;

    // Dome Armor Lv.6: Emergency Aegis triggers once per run below 25% HP.
    var emergencyAegisTriggered = false;
    if (runModifiers.hasEmergencyAegis &&
        !nextState.emergencyAegisUsed &&
        nextState.status == RunStatus.active &&
        nextState.domeMaxHp > 0 &&
        (nextState.domeHp / nextState.domeMaxHp) <= 0.25) {
      nextState = nextState.triggerEmergencyAegis();
      emergencyAegisTriggered = true;
    }

    runStateNotifier.value = nextState;

    if (shieldShattered && runModifiers.hasShieldNova) {
      _triggerShieldNova();
    }
    if (hullDamaged &&
        nextState.domeHp > 0 &&
        runModifiers.hasReactiveBulkhead) {
      _triggerReactiveBulkhead();
    }
    if (emergencyAegisTriggered) {
      _triggerEmergencyAegisBurst();
    }

    _triggerDomeImpactFeedback(
      hullDamaged: hullDamaged,
      breached: nextState.status == RunStatus.defeat,
      shakeIntensity: shakeIntensity,
      shakeDuration: shakeDuration,
    );
    if (world.isLoaded) {
      world.dome.triggerDamagePulse();
    }
    _emitRunOutcomeIfEnded();
  }

  void _triggerShieldNova() {
    final origin = Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY);
    if (world.isLoaded) {
      world.add(
        ShockwaveRingComponent(
          center: origin,
          color: const Color(0xFF38BDF8),
          startRadius: 20.0,
          endRadius: 160.0,
          durationSeconds: 0.30,
          strokeWidth: 3.4,
        ),
      );
    }
    const radiusSq = 160.0 * 160.0;
    for (final enemy in List<EnemyComponent>.of(_activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      if (enemy.position.distanceToSquared(origin) <= radiusSq) {
        enemy.applyKnockback(28.0);
        enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: 18.0,
            element: ElementType.electric,
            appliedStatusTag: StatusTag.shocked,
            statusDurationSeconds: 2.2,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
      }
    }
    _setSynergyCallout('SHIELD NOVA!');
  }

  void _triggerReactiveBulkhead() {
    final origin = Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY);
    if (world.isLoaded) {
      world.add(
        ShockwaveRingComponent(
          center: origin,
          color: const Color(0xFFFFD166),
          startRadius: 22.0,
          endRadius: 180.0,
          durationSeconds: 0.28,
          strokeWidth: 3.2,
        ),
      );
    }
    const radiusSq = 180.0 * 180.0;
    for (final enemy in List<EnemyComponent>.of(_activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      if (enemy.position.distanceToSquared(origin) <= radiusSq) {
        enemy.applyKnockback(36.0);
      }
    }
    _setSynergyCallout('REACTIVE BULKHEAD!');
  }

  void _triggerEmergencyAegisBurst() {
    final origin = Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY);
    if (world.isLoaded) {
      world.add(
        ShockwaveRingComponent(
          center: origin,
          color: const Color(0xFFFFD166),
          startRadius: 26.0,
          endRadius: 240.0,
          durationSeconds: 0.38,
          strokeWidth: 4.0,
        ),
      );
    }
    const radiusSq = 240.0 * 240.0;
    for (final enemy in List<EnemyComponent>.of(_activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      if (enemy.position.distanceToSquared(origin) <= radiusSq) {
        enemy.applyKnockback(44.0);
      }
    }
    triggerScreenFlash(
      const Color(0xFFFFD166),
      intensity: 0.32,
      durationSeconds: 0.32,
    );
    feedbackService.playSfx(GameSfxKind.orbitalUlt, pitchScale: 1.12);
    feedbackService.playHaptic(GameHapticKind.heavy);
    _setSynergyCallout('EMERGENCY AEGIS!');
  }

  void _fireShieldArcDischarge() {
    final origin = Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY);
    final candidates =
        _activeEnemies
            .where((enemy) => enemy.isMounted && !enemy.isDead)
            .toList()
          ..sort(
            (a, b) => a.position
                .distanceToSquared(origin)
                .compareTo(b.position.distanceToSquared(origin)),
          );
    if (candidates.isEmpty) {
      return;
    }
    final targets = candidates.take(3).toList();
    final chain = <Vector2>[origin];
    for (final target in targets) {
      chain.add(target.position.clone());
      target.applyHit(
        DamageRequest(
          targetEnemyId: target.enemyId,
          baseDamage: 24.0,
          element: ElementType.electric,
          appliedStatusTag: StatusTag.shocked,
          statusDurationSeconds: 2.0,
          targetX: target.position.x,
          targetY: target.position.y,
        ),
      );
    }
    if (world.isLoaded) {
      world.add(
        BeamPolylineVfxComponent(
          points: chain,
          color: const Color(0xFF38BDF8),
          durationSeconds: 0.24,
          strokeWidth: 2.8,
        ),
      );
    }
    feedbackService.playSfx(GameSfxKind.elementReaction, pitchScale: 1.18);
    _setSynergyCallout('ARC DISCHARGE!');
  }

  void _triggerDomeImpactFeedback({
    required bool hullDamaged,
    required bool breached,
    required double shakeIntensity,
    required double shakeDuration,
  }) {
    if (runState.godShieldEnabled) {
      return;
    }
    triggerCameraShake(
      intensity: breached
          ? 8.5
          : (hullDamaged ? shakeIntensity + 1.5 : shakeIntensity),
      durationSeconds: breached ? 0.32 : shakeDuration,
    );
    if (breached) {
      triggerHitStop(0.055, ignoreCooldown: true);
      triggerScreenFlash(
        const Color(0xFFFB7185),
        intensity: 0.40,
        durationSeconds: 0.36,
      );
      feedbackService.playSfx(GameSfxKind.domeBreach);
      feedbackService.playHaptic(GameHapticKind.heavy);
    } else if (hullDamaged) {
      triggerScreenFlash(
        const Color(0xFFFB7185),
        intensity: 0.28,
        durationSeconds: 0.26,
      );
      feedbackService.playSfx(GameSfxKind.domeHullHit);
      feedbackService.playHaptic(GameHapticKind.medium);
    } else {
      triggerScreenFlash(
        const Color(0xFF38BDF8),
        intensity: 0.14,
        durationSeconds: 0.16,
      );
      feedbackService.playSfx(GameSfxKind.domeShieldHit);
      feedbackService.playHaptic(GameHapticKind.light);
    }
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
    feedbackService.playSfx(GameSfxKind.uiClick);
    feedbackService.playHaptic(GameHapticKind.selection);
  }

  /// Cycles through [TargetPriority] modes in order.
  void cycleTargetPriority() {
    setTargetPriority(runState.targetPriority.next());
  }

  /// Handles magnetic tap-to-focus on the arena background: snaps to the
  /// nearest enemy within a generous `+26px` thumb forgiveness radius, or
  /// clears Force Focus when tapping open space.
  void handleArenaBackgroundTap(Vector2 worldPos) {
    if (_isDisposed || isSimulationPaused) {
      return;
    }
    const magneticPadding = 26.0;
    EnemyComponent? nearest;
    var bestDistSq = double.infinity;
    for (final enemy in _activeEnemies) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      final maxRadius = enemy.stats.radius + magneticPadding;
      final distSq = enemy.position.distanceToSquared(worldPos);
      if (distSq <= maxRadius * maxRadius && distSq < bestDistSq) {
        bestDistSq = distSq;
        nearest = enemy;
      }
    }
    if (nearest != null) {
      toggleForceFocus(nearest.enemyId);
      if (world.isLoaded) {
        world.add(
          ShockwaveRingComponent(
            center: nearest.position.clone(),
            color: nearest.isSalvageDrone
                ? const Color(0xFFFFD166)
                : const Color(0xFF38BDF8),
            startRadius: nearest.stats.radius + 14.0,
            endRadius: nearest.stats.radius + 2.0,
            durationSeconds: 0.16,
            strokeWidth: 2.0,
          ),
        );
      }
      return;
    }
    clearForceFocus();
  }

  /// Locks Force Focus onto [enemyId], or unlocks if it was already locked.
  void toggleForceFocus(String enemyId) {
    _invalidateTargetCache();
    final nextId = runState.forcedTargetEnemyId == enemyId ? null : enemyId;
    runStateNotifier.value = runState.setForcedTarget(nextId);
    feedbackService.playSfx(
      GameSfxKind.focusLock,
      pitchScale: nextId != null ? 1.05 : 0.85,
    );
    feedbackService.playHaptic(GameHapticKind.selection);
  }

  /// Clears any active Force Focus target lock.
  void clearForceFocus() {
    if (runState.forcedTargetEnemyId != null) {
      _invalidateTargetCache();
      runStateNotifier.value = runState.setForcedTarget(null);
      feedbackService.playSfx(GameSfxKind.uiClick, pitchScale: 0.88);
      feedbackService.playHaptic(GameHapticKind.selection);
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
    if (paused) {
      _hitStopRemaining = 0.0;
    }
    runStateNotifier.value = runState.setPaused(paused);
  }

  /// Toggles explicit pause state.
  void togglePause() {
    feedbackService.playSfx(GameSfxKind.uiClick);
    feedbackService.playHaptic(GameHapticKind.selection);
    setPaused(!runState.isPaused);
  }

  /// Toggles simulation speed between `1.0x` and `2.0x`.
  void toggleGameSpeed() {
    runStateNotifier.value = runState.toggleGameSpeed();
    feedbackService.playSfx(
      GameSfxKind.uiClick,
      pitchScale: runState.gameSpeedMultiplier > 1.5 ? 1.18 : 0.92,
    );
    feedbackService.playHaptic(GameHapticKind.selection);
  }

  /// Opens a 3-card level-up draft offer (consuming one level-up if ready).
  void openDraftOffer() {
    _hitStopRemaining = 0.0;
    if (runState.canLevelUp) {
      runStateNotifier.value = runState.consumeLevelUp();
    }
    activeDraftOffer.value = draftEngine.generateOffer(_buildDraftContext());
    feedbackService.playSfx(GameSfxKind.levelUp);
    feedbackService.playHaptic(GameHapticKind.light);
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
        if (world.isLoaded) {
          final accent = colorForElement(card.element);
          world.add(
            ShockwaveRingComponent(
              center: Vector2(
                ArenaConstants.guardianX,
                ArenaConstants.guardianY,
              ),
              color: accent,
              startRadius: 12.0,
              endRadius: 56.0,
              durationSeconds: 0.26,
              strokeWidth: 2.6,
            ),
          );
        }
      case DraftCardKind.fusionCard:
        if (card.fusionPair != null) {
          activateFusion(card.fusionPair!.first, card.fusionPair!.second);
        }
    }

    feedbackService.playSfx(GameSfxKind.cardPick);
    feedbackService.playHaptic(GameHapticKind.selection);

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
    var nextState = runState.decrementReroll();
    if (runModifiers.hasRerollShieldRestore) {
      nextState = nextState.restoreShield(15.0);
    }
    runStateNotifier.value = nextState;
    activeDraftOffer.value = draftEngine.generateOffer(
      _buildDraftContext(),
      preferUpgradeOrFusion: runModifiers.hasSmartReroll,
    );
    feedbackService.playSfx(GameSfxKind.uiClick, pitchScale: 1.15);
    feedbackService.playHaptic(GameHapticKind.selection);
    return true;
  }

  /// Input buffer window (seconds) for Ultimate taps just before cooldown ends.
  static const double ultimateInputBufferSeconds = 0.35;

  /// Triggers Ult 1 (Overdrive Pulse: 2x fire rate for 5s), or queues it for
  /// `0.35s` when tapped just before cooldown finishes.
  bool triggerOverdrivePulse() {
    if (isSimulationPaused) {
      return false;
    }
    final ult = runState.overdriveUlt;
    if (!ult.isReady) {
      if (ult.remainingCooldownSeconds <= ultimateInputBufferSeconds) {
        bufferedUltimateNotifier.value = UltimateId.overdrivePulse;
        _ultBufferRemaining = ultimateInputBufferSeconds;
        feedbackService.playSfx(GameSfxKind.uiClick, pitchScale: 1.18);
        feedbackService.playHaptic(GameHapticKind.selection);
      }
      return false;
    }
    bufferedUltimateNotifier.value = null;
    _ultBufferRemaining = 0.0;
    runStateNotifier.value = runState.triggerOverdriveUlt();
    world.add(
      ShockwaveRingComponent(
        center: Vector2(ArenaConstants.guardianX, ArenaConstants.guardianY),
        color: const Color(0xFF38BDF8),
        startRadius: 16.0,
        endRadius: 108.0,
        durationSeconds: 0.36,
        strokeWidth: 3.4,
      ),
    );
    triggerCameraShake(intensity: 4.2, durationSeconds: 0.20);
    triggerScreenFlash(
      const Color(0xFF38BDF8),
      intensity: 0.26,
      durationSeconds: 0.28,
    );
    feedbackService.playSfx(GameSfxKind.overdriveUlt);
    feedbackService.playHaptic(GameHapticKind.medium);
    _setSynergyCallout('OVERDRIVE PULSE!');
    return true;
  }

  /// Triggers Ult 2 (Orbital Shield Repair + EMP Sweep across arena), or queues
  /// it for `0.35s` when tapped just before cooldown finishes.
  bool triggerOrbitalSweep() {
    if (isSimulationPaused) {
      return false;
    }
    final ult = runState.orbitalUlt;
    if (!ult.isReady) {
      if (ult.remainingCooldownSeconds <= ultimateInputBufferSeconds) {
        bufferedUltimateNotifier.value = UltimateId.orbitalRepair;
        _ultBufferRemaining = ultimateInputBufferSeconds;
        feedbackService.playSfx(GameSfxKind.uiClick, pitchScale: 1.18);
        feedbackService.playHaptic(GameHapticKind.selection);
      }
      return false;
    }
    bufferedUltimateNotifier.value = null;
    _ultBufferRemaining = 0.0;
    runStateNotifier.value = runState.triggerOrbitalUlt();
    world.add(
      ShockwaveRingComponent(
        center: Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY),
        color: const Color(0xFF34D399),
        startRadius: 24.0,
        endRadius: 360.0,
        durationSeconds: 0.45,
        strokeWidth: 4.2,
      ),
    );
    triggerHitStop(0.035, ignoreCooldown: true);
    triggerCameraShake(intensity: 6.0, durationSeconds: 0.28);
    triggerScreenFlash(
      const Color(0xFF34D399),
      intensity: 0.30,
      durationSeconds: 0.32,
    );
    feedbackService.playSfx(GameSfxKind.orbitalUlt);
    feedbackService.playHaptic(GameHapticKind.heavy);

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
    _weaknessMarkedKillIds.remove(enemy.enemyId);
    _invalidateTargetCache();
    reactionEngine.clearEnemy(enemy.enemyId);
  }

  void _grantSalvageDroneReward(SalvageDroneComponent drone) {
    final stage = StageCatalog.stageFor(stageNumber);
    final roll = _vfxRandom.nextInt(3);
    var nextState = runState.recordEnemyKill(
      enemyId: drone.enemyId,
      xp: drone.stats.xpReward,
      scrap: 0,
    );
    String rewardLabel;
    if (roll == 0) {
      final jackpot =
          ((35 + _vfxRandom.nextInt(21)) *
                  stage.scrapMultiplier *
                  runModifiers.scrapEarnedMultiplier *
                  nextState.comboStreak.scrapMultiplier)
              .round();
      nextState = nextState.grantBonusScrap(jackpot);
      rewardLabel = '+$jackpot SCRAP JACKPOT!';
    } else if (roll == 1) {
      nextState = nextState.rechargeAllUltimates();
      rewardLabel = 'ULT OVERCHARGE!';
    } else {
      nextState = nextState
          .grantReroll(1)
          .restoreShield(nextState.domeMaxShield);
      rewardLabel = '+1 REROLL & SHIELD!';
    }
    runStateNotifier.value = nextState;

    triggerHitStop(0.032, ignoreCooldown: true);
    triggerCameraShake(intensity: 5.2, durationSeconds: 0.22);
    triggerScreenFlash(
      const Color(0xFFFFD166),
      intensity: 0.24,
      durationSeconds: 0.26,
    );
    feedbackService.playSfx(GameSfxKind.bossKill, pitchScale: 1.18);
    feedbackService.playHaptic(GameHapticKind.medium);
    _setSynergyCallout(rewardLabel);
    if (floatingCalloutsEnabled.value) {
      floatingCalloutPool.spawnCallout(
        world,
        text: rewardLabel,
        origin: drone.position + Vector2(0, -14.0),
        color: const Color(0xFFFFD166),
        fontSize: 13.0,
        popScale: 1.48,
      );
    }

    if (autoOpenDraftOnLevelUp &&
        nextState.canLevelUp &&
        activeDraftOffer.value == null) {
      openDraftOffer();
    }
  }

  /// Handles an enemy killed by Guardian/turret damage.
  void onEnemyDefeated(EnemyComponent enemy) {
    if (_isDisposed || !_activeEnemies.remove(enemy)) {
      return;
    }
    _invalidateTargetCache();
    reactionEngine.clearEnemy(enemy.enemyId);
    spawnEnemyDeathVfx(enemy);

    if (enemy is SalvageDroneComponent) {
      _weaknessMarkedKillIds.remove(enemy.enemyId);
      _grantSalvageDroneReward(enemy);
      return;
    }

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
                runModifiers.scrapEarnedMultiplier *
                runState.comboStreak.scrapMultiplier)
            .round();
    final isMiniBoss = enemy.stats.archetype == EnemyArchetype.miniBoss;
    final isStageBoss = enemy.stats.archetype == EnemyArchetype.stageBoss;
    final blueprints = isStageBoss ? 2 : (isMiniBoss ? 1 : 0);
    var nextState = runState.recordEnemyKill(
      enemyId: enemy.enemyId,
      xp: enemy.stats.xpReward,
      scrap: scaledScrap,
      blueprints: blueprints,
      isMiniBoss: isMiniBoss,
      isStageBoss: isStageBoss,
      healOnBossKill: runModifiers.hasBossKillHealChip,
    );
    if (_weaknessMarkedKillIds.remove(enemy.enemyId) &&
        runModifiers.hasWeaknessUltCdrChip) {
      nextState = nextState.reduceUltimateCooldowns(0.4);
    }

    if (isMiniBoss || isStageBoss) {
      triggerHitStop(isStageBoss ? 0.070 : 0.045, ignoreCooldown: true);
      triggerCameraShake(
        intensity: isStageBoss ? 9.5 : 7.0,
        durationSeconds: isStageBoss ? 0.36 : 0.26,
      );
      triggerScreenFlash(
        isStageBoss ? const Color(0xFF34D399) : const Color(0xFFFFD166),
        intensity: isStageBoss ? 0.32 : 0.24,
        durationSeconds: 0.30,
      );
      feedbackService.playSfx(GameSfxKind.bossKill);
      feedbackService.playHaptic(GameHapticKind.heavy);
    } else {
      final streak = nextState.comboStreak;
      feedbackService.playSfx(
        GameSfxKind.enemyKill,
        pitchScale:
            0.94 + math.min(0.32, streak.tier * 0.07 + streak.count * 0.004),
      );
    }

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
    _weaknessMarkedKillIds.remove(enemy.enemyId);
    _invalidateTargetCache();
    reactionEngine.clearEnemy(enemy.enemyId);
    if (enemy.isSalvageDrone) {
      return;
    }
    _applyDomeDamageInternal(
      enemy.scaledDomeDamage,
      shakeIntensity: 4.5,
      shakeDuration: 0.18,
      clearFocusEnemyId: enemy.enemyId,
      allowShieldGate: !enemy.stats.isBoss,
    );
  }

  void _emitRunOutcomeIfEnded() {
    if (_isDisposed ||
        _runOutcomeEmitted ||
        runState.status == RunStatus.active) {
      return;
    }
    _runOutcomeEmitted = true;
    if (runState.status == RunStatus.victory) {
      triggerScreenFlash(
        const Color(0xFF34D399),
        intensity: 0.30,
        durationSeconds: 0.38,
      );
      feedbackService.playSfx(GameSfxKind.victory);
      feedbackService.playHaptic(GameHapticKind.heavy);
    }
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
    _weaknessMarkedKillIds.clear();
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
      world.screenFlash.reset();
    }

    _enemySequence = 0;
    _activeHitDepth = 0;
    _combatElapsedSeconds = 0.0;
    _calloutClearTimer = 0.0;
    _shakeTimeRemaining = 0.0;
    _shakeIntensity = 0.0;
    _hitStopRemaining = 0.0;
    _hitStopCooldown = 0.0;
    _ultBufferRemaining = 0.0;
    bufferedUltimateNotifier.value = null;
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
    _isBootstrappingLoadout = true;
    try {
      for (final entry in initialLoadout.entries) {
        equipTurret(entry.key, entry.value.weaponId, level: entry.value.level);
      }
      if (initialLoadout.isEmpty && runModifiers.hasTurretStartChip) {
        equipTurret(1, runModifiers.starterTurretWeapon, level: 1);
      }
      if (initialLoadout.isNotEmpty) {
        activateAllEligibleFusions();
      }
    } finally {
      _isBootstrappingLoadout = false;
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

    if (_hitStopCooldown > 0) {
      _hitStopCooldown = math.max(0.0, _hitStopCooldown - dt);
    }
    if (world.isLoaded) {
      world.screenFlash.tickRaw(dt);
    }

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

    // Brief micro hit-stop freezes world motion while shake/flash still feel alive.
    var simDt = dt;
    if (_hitStopRemaining > 0) {
      if (dt <= _hitStopRemaining) {
        _hitStopRemaining = math.max(0.0, _hitStopRemaining - dt);
        _combatElapsedSeconds += dt * runState.gameSpeedMultiplier;
        super.update(0.0);
        return;
      }
      simDt = dt - _hitStopRemaining;
      _hitStopRemaining = 0.0;
    }

    final scaledDt = simDt * runState.gameSpeedMultiplier;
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

    _combatElapsedSeconds += dt * runState.gameSpeedMultiplier;
    final prevShield = runState.domeShield;
    var nextState = runState
        .tickShieldRegen(scaledDt)
        .tickUltimates(
          scaledDt *
              runModifiers.ultimateChargeRateMultiplier *
              runState.comboStreak.ultimateChargeMultiplier,
        )
        .tickComboStreak(scaledDt);

    final shieldJustRefilled =
        runModifiers.hasShieldArcDischarge &&
        prevShield < nextState.domeMaxShield &&
        nextState.domeShield >= nextState.domeMaxShield;

    if (autoStartWaves) {
      final previousWave = nextState.currentWave;
      final combatEnemyCount = _activeEnemies
          .where((enemy) => !enemy.isSalvageDrone)
          .length;
      final spawns = _stageDirector.update(
        scaledDt,
        activeEnemyCount: combatEnemyCount,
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
        _maybeSpawnSalvageDroneForWave(nextState.currentWave);
      }
      if (_stageDirector.isStageCompleted &&
          !_activeEnemies.any((enemy) => !enemy.isSalvageDrone)) {
        for (final drone in List<EnemyComponent>.of(_activeEnemies)) {
          drone.removeFromParent();
        }
        _activeEnemies.clear();
        nextState = nextState.markVictory();
      }
    }

    runStateNotifier.value = nextState;

    if (shieldJustRefilled && nextState.status == RunStatus.active) {
      _fireShieldArcDischarge();
    }

    // Consume buffered Ultimate tap as soon as cooldown finishes.
    final buffered = bufferedUltimateNotifier.value;
    if (buffered != null) {
      _ultBufferRemaining = math.max(0.0, _ultBufferRemaining - scaledDt);
      if (buffered == UltimateId.overdrivePulse &&
          runState.overdriveUlt.isReady) {
        triggerOverdrivePulse();
      } else if (buffered == UltimateId.orbitalRepair &&
          runState.orbitalUlt.isReady) {
        triggerOrbitalSweep();
      } else if (_ultBufferRemaining <= 0.0) {
        bufferedUltimateNotifier.value = null;
      }
    }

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
    _weaknessMarkedKillIds.clear();
    _invalidateTargetCache();
    _equippedTurrets.clear();
    projectilePool.clear();
    particlePool.clear();
    floatingCalloutPool.clear();
    feedbackService.dispose();
    performanceMonitor.dispose();
    showDevPerfOverlay.dispose();
    swarmConfigNotifier.dispose();
    floatingCalloutsEnabled.dispose();
    reducedVfxEnabled.dispose();
    soundEnabledNotifier.dispose();
    hapticsEnabledNotifier.dispose();
    latestRunOutcome.dispose();
    activeDraftOffer.dispose();
    hiveScanNotifier.dispose();
    latestSynergyCallout.dispose();
    loadoutRevision.dispose();
    godShieldNotifier.dispose();
    bufferedUltimateNotifier.dispose();
    runStateNotifier.dispose();
  }
}
