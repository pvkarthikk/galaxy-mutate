import 'dart:math' as math;

import '../combat/hit_event.dart';
import '../weapons/weapon_catalog.dart';
import '../weapons/weapon_id.dart';
import 'fusion_models.dart';

/// Declarative Layer-2 Fusion Matrix covering all 45 weapon pairs (90 directional
/// Trigger × Donated Mini-Payload combinations).
abstract final class FusionCatalog {
  /// Synergy profiles for all 10 modular weapons.
  static const Map<WeaponId, WeaponSynergyProfile> profiles =
      <WeaponId, WeaponSynergyProfile>{
        WeaponId.aeroShotgun: WeaponSynergyProfile(
          weaponId: WeaponId.aeroShotgun,
          triggerType: TriggerEventType.shotgunPelletBurst,
          triggerPrefix: 'Buckshot',
          triggerClause: 'Shotgun blasts',
          payloadType: MiniPayloadType.shrapnelBurst,
          payloadNoun: 'Shrapnel Burst',
          payloadClause: 'eject a kinetic shrapnel mine burst',
          payloadDamageRatio: 0.45,
          cooldownSeconds: 0.45,
        ),
        WeaponId.hyperRailgun: WeaponSynergyProfile(
          weaponId: WeaponId.hyperRailgun,
          triggerType: TriggerEventType.railgunWallRicochet,
          triggerPrefix: 'Hyper',
          triggerClause: 'Railgun penetrations',
          payloadType: MiniPayloadType.miniRailSlug,
          payloadNoun: 'Rail Lance',
          payloadClause: 'fire a piercing mini-rail slug',
          payloadDamageRatio: 0.55,
          cooldownSeconds: 0.55,
        ),
        WeaponId.flamewheel: WeaponSynergyProfile(
          weaponId: WeaponId.flamewheel,
          triggerType: TriggerEventType.flamewheelBounce,
          triggerPrefix: 'Blaze',
          triggerClause: 'Flamewheel rebounds',
          payloadType: MiniPayloadType.emberSaw,
          payloadNoun: 'Ember Saw',
          payloadClause: 'spin out a searing mini-sawblade',
          payloadDamageRatio: 0.45,
          cooldownSeconds: 0.45,
        ),
        WeaponId.skyBarrage: WeaponSynergyProfile(
          weaponId: WeaponId.skyBarrage,
          triggerType: TriggerEventType.barrageMissileImpact,
          triggerPrefix: 'Salvo',
          triggerClause: 'Missile detonations',
          payloadType: MiniPayloadType.microMissile,
          payloadNoun: 'Micro-Missile',
          payloadClause: 'drop an incendiary micro-missile',
          payloadDamageRatio: 0.48,
          cooldownSeconds: 0.50,
        ),
        WeaponId.teslaCoil: WeaponSynergyProfile(
          weaponId: WeaponId.teslaCoil,
          triggerType: TriggerEventType.teslaChainJump,
          triggerPrefix: 'Volt',
          triggerClause: 'Tesla arc jumps',
          payloadType: MiniPayloadType.arcSpark,
          payloadNoun: 'Arc Spark',
          payloadClause: 'zap a nearby foe with chain lightning',
          payloadDamageRatio: 0.42,
          cooldownSeconds: 0.40,
        ),
        WeaponId.stormSpire: WeaponSynergyProfile(
          weaponId: WeaponId.stormSpire,
          triggerType: TriggerEventType.stormBoltStrike,
          triggerPrefix: 'Tempest',
          triggerClause: 'Sky-bolt strikes',
          payloadType: MiniPayloadType.miniSkyBolt,
          payloadNoun: 'Thunder Spike',
          payloadClause: 'call down a localized thunder spike',
          payloadDamageRatio: 0.52,
          cooldownSeconds: 0.50,
        ),
        WeaponId.prismLaser: WeaponSynergyProfile(
          weaponId: WeaponId.prismLaser,
          triggerType: TriggerEventType.prismBeamRefract,
          triggerPrefix: 'Prism',
          triggerClause: 'Prism refractions',
          payloadType: MiniPayloadType.splitLaserRay,
          payloadNoun: 'Refract Ray',
          payloadClause: 'split an energy ray toward adjacent foes',
          payloadDamageRatio: 0.44,
          cooldownSeconds: 0.42,
        ),
        WeaponId.focusBeam: WeaponSynergyProfile(
          weaponId: WeaponId.focusBeam,
          triggerType: TriggerEventType.focusLockTick,
          triggerPrefix: 'Focused',
          triggerClause: 'Focus Beam lock ticks',
          payloadType: MiniPayloadType.searingPulse,
          payloadNoun: 'Core Pulse',
          payloadClause: 'emit a high-crit energy core pulse',
          payloadDamageRatio: 0.50,
          cooldownSeconds: 0.42,
        ),
        WeaponId.hivePod: WeaponSynergyProfile(
          weaponId: WeaponId.hivePod,
          triggerType: TriggerEventType.hiveWaspStrike,
          triggerPrefix: 'Swarm',
          triggerClause: 'Micro-wasp strikes',
          payloadType: MiniPayloadType.seekerWasp,
          payloadNoun: 'Seeker Wasp',
          payloadClause: 'release an autonomous seeker wasp',
          payloadDamageRatio: 0.42,
          cooldownSeconds: 0.42,
        ),
        WeaponId.gravityVortex: WeaponSynergyProfile(
          weaponId: WeaponId.gravityVortex,
          triggerType: TriggerEventType.gravityWellPulse,
          triggerPrefix: 'Singularity',
          triggerClause: 'Vortex gravity pulses',
          payloadType: MiniPayloadType.microVortex,
          payloadNoun: 'Gravity Pinch',
          payloadClause: 'spawn a compact gravity pinch',
          payloadDamageRatio: 0.45,
          cooldownSeconds: 0.55,
        ),
      };

  static final List<FusionPairSpec> _allPairs = _buildAllPairs();

  static final Map<WeaponPairKey, FusionPairSpec> _byPairKey =
      Map<WeaponPairKey, FusionPairSpec>.unmodifiable(
        <WeaponPairKey, FusionPairSpec>{
          for (final pair in _allPairs) pair.pairKey: pair,
        },
      );

  static final Map<(WeaponId, WeaponId), DirectionalFusionSpec>
  _byDirection = Map<(WeaponId, WeaponId), DirectionalFusionSpec>.unmodifiable(
    <(WeaponId, WeaponId), DirectionalFusionSpec>{
      for (final pair
          in _allPairs) ...<(WeaponId, WeaponId), DirectionalFusionSpec>{
        (pair.forward.triggerWeapon, pair.forward.payloadWeapon): pair.forward,
        (pair.reverse.triggerWeapon, pair.reverse.payloadWeapon): pair.reverse,
      },
    },
  );

  /// All 45 unordered weapon fusion pairs.
  static List<FusionPairSpec> get allPairs => _allPairs;

  /// All 90 directional `Trigger × Payload` fusion combinations.
  static List<DirectionalFusionSpec> get allDirectionalCombos =>
      List<DirectionalFusionSpec>.unmodifiable(_byDirection.values);

  /// Returns the [WeaponSynergyProfile] for [weaponId].
  static WeaponSynergyProfile profileFor(WeaponId weaponId) =>
      profiles[weaponId]!;

  /// Looks up the [FusionPairSpec] for two distinct weapons [a] and [b].
  static FusionPairSpec pairFor(WeaponId a, WeaponId b) =>
      _byPairKey[WeaponPairKey(a, b)]!;

  /// Looks up the directional spec where [triggerWeapon] invokes [payloadWeapon].
  static DirectionalFusionSpec directionalFor(
    WeaponId triggerWeapon,
    WeaponId payloadWeapon,
  ) {
    if (triggerWeapon == payloadWeapon) {
      throw ArgumentError('Directional fusion requires two distinct weapons.');
    }
    return _byDirection[(triggerWeapon, payloadWeapon)]!;
  }

  /// Whether two equipped weapons unlock their Fusion Card (`a != b`, both Lv.2+).
  static bool isEligiblePair({
    required WeaponId a,
    required int levelA,
    required WeaponId b,
    required int levelB,
  }) {
    return a != b && levelA >= 2 && levelB >= 2;
  }

  static List<FusionPairSpec> _buildAllPairs() {
    const weapons = WeaponId.values;
    final pairs = <FusionPairSpec>[];
    for (var i = 0; i < weapons.length; i++) {
      for (var j = i + 1; j < weapons.length; j++) {
        final a = weapons[i];
        final b = weapons[j];
        final key = WeaponPairKey(a, b);
        final forward = _buildDirectional(a, b);
        final reverse = _buildDirectional(b, a);
        final profileA = profiles[a]!;
        final profileB = profiles[b]!;
        final pairName = '${profileA.triggerPrefix} ${profileB.payloadNoun}';

        pairs.add(
          FusionPairSpec(
            pairKey: key,
            weaponA: a,
            weaponB: b,
            pairName: pairName,
            summary: '${forward.description} ${reverse.description}',
            forward: forward,
            reverse: reverse,
          ),
        );
      }
    }
    return List<FusionPairSpec>.unmodifiable(pairs);
  }

  static DirectionalFusionSpec _buildDirectional(
    WeaponId trigger,
    WeaponId payload,
  ) {
    final triggerProfile = profiles[trigger]!;
    final payloadProfile = profiles[payload]!;
    return DirectionalFusionSpec(
      triggerWeapon: trigger,
      payloadWeapon: payload,
      name: '${triggerProfile.triggerPrefix} ${payloadProfile.payloadNoun}',
      description:
          '${triggerProfile.triggerClause} ${payloadProfile.payloadClause}.',
      triggerType: triggerProfile.triggerType,
      payloadType: payloadProfile.payloadType,
      cooldownSeconds: triggerProfile.cooldownSeconds,
      payloadDamageRatio: payloadProfile.payloadDamageRatio,
    );
  }
}

/// Tracks unique fusion pairs discovered during combat or across runs.
class ComboDiscoveryTracker {
  /// Creates a [ComboDiscoveryTracker] with optional initial keys & callback.
  ComboDiscoveryTracker({
    Iterable<WeaponPairKey> initialDiscovered = const <WeaponPairKey>[],
    this.onDiscovery,
  }) {
    _discovered.addAll(initialDiscovered);
  }

  final Set<WeaponPairKey> _discovered = <WeaponPairKey>{};

  /// Optional listener invoked whenever a new fusion pair is discovered.
  final void Function(ComboDiscoveryEvent event)? onDiscovery;

  /// Read-only set of discovered fusion pairs.
  Set<WeaponPairKey> get discoveredPairs =>
      Set<WeaponPairKey>.unmodifiable(_discovered);

  /// Total unique pairs discovered out of 45.
  int get discoveryCount => _discovered.length;

  /// Whether [pairKey] has already been discovered.
  bool isDiscovered(WeaponPairKey pairKey) => _discovered.contains(pairKey);

  /// Records a fusion trigger and returns a [ComboDiscoveryEvent] if newly
  /// discovered, otherwise returns `null`.
  ComboDiscoveryEvent? recordTrigger({
    required WeaponPairKey pairKey,
    required WeaponId triggerWeapon,
    required WeaponId payloadWeapon,
    required double elapsedTimeSeconds,
  }) {
    if (!_discovered.add(pairKey)) {
      return null;
    }

    final spec = FusionCatalog.pairFor(pairKey.first, pairKey.second);
    final event = ComboDiscoveryEvent(
      pairKey: pairKey,
      pairName: spec.pairName,
      triggerWeapon: triggerWeapon,
      payloadWeapon: payloadWeapon,
      discoveredAtSeconds: elapsedTimeSeconds,
      totalDiscoveredCount: _discovered.length,
    );
    onDiscovery?.call(event);
    return event;
  }

  /// Merges [keys] into the discovered set (e.g. from saved Codex data).
  void restoreDiscovered(Iterable<WeaponPairKey> keys) {
    _discovered.addAll(keys);
  }
}

/// Dispatches rate-limited donated mini-payloads with strict `maxDepth = 1`.
class PayloadDispatcher {
  /// Creates a [PayloadDispatcher].
  PayloadDispatcher({this.discoveryTracker});

  /// Hard recursion depth cap preventing infinite payload cascades.
  static const int maxDepth = 1;

  /// Maximum donated mini-payloads spawned from a single hit event.
  static const int maxPayloadsPerHit = 3;

  /// Maximum entries retained in [recentChainLog].
  static const int maxChainLogEntries = 12;

  /// Optional tracker notified whenever a fusion triggers.
  final ComboDiscoveryTracker? discoveryTracker;

  final Set<WeaponPairKey> _activeFusions = <WeaponPairKey>{};
  final Map<String, double> _lastTriggerTimeByLink = <String, double>{};
  final Map<String, int> _activationCountsByLink = <String, int>{};
  final List<String> _recentChainLog = <String>[];
  int _totalActivations = 0;

  /// Total Layer-2 donated mini-payload activations in this run.
  int get totalActivations => _totalActivations;

  /// Activation counts keyed by directional `'<trigger>-><payload>'` link.
  Map<String, int> get activationCountsByLink =>
      Map<String, int>.unmodifiable(_activationCountsByLink);

  /// Recent directional fusion chain log for debug inspection.
  List<String> get recentChainLog => List<String>.unmodifiable(_recentChainLog);

  /// Read-only view of currently active fusion pairs.
  Set<WeaponPairKey> get activeFusions =>
      Set<WeaponPairKey>.unmodifiable(_activeFusions);

  /// Activates fusion between distinct weapons [a] and [b].
  bool activateFusion(WeaponId a, WeaponId b) {
    if (a == b) {
      return false;
    }
    return _activeFusions.add(WeaponPairKey(a, b));
  }

  /// Deactivates fusion between [a] and [b].
  bool deactivateFusion(WeaponId a, WeaponId b) {
    if (a == b) {
      return false;
    }
    return _activeFusions.remove(WeaponPairKey(a, b));
  }

  /// Clears active fusions, rate-limit cooldowns, and telemetry metrics.
  void clearFusions() {
    _activeFusions.clear();
    _lastTriggerTimeByLink.clear();
    _activationCountsByLink.clear();
    _recentChainLog.clear();
    _totalActivations = 0;
  }

  /// Clears rate-limit timers while keeping active fusions intact.
  void resetCooldowns() => _lastTriggerTimeByLink.clear();

  /// Evaluates [event] against [activeFusions] and emits bounded
  /// [PayloadSpawnCommand]s (`recursionDepth == 1`).
  List<PayloadSpawnCommand> onHitEvent(
    HitEvent event, {
    required double elapsedTimeSeconds,
  }) {
    final source = event.sourceWeaponId;
    if (source == null ||
        event.isReactionDamage ||
        event.recursionDepth >= maxDepth ||
        _activeFusions.isEmpty) {
      return const <PayloadSpawnCommand>[];
    }

    final safeElapsed = elapsedTimeSeconds.isFinite ? elapsedTimeSeconds : 0.0;
    final commands = <PayloadSpawnCommand>[];
    final baseForScaling = event.rawDamage > 0
        ? event.rawDamage
        : event.finalDamage;
    if (baseForScaling <= 0 || !baseForScaling.isFinite) {
      return const <PayloadSpawnCommand>[];
    }

    // Sort active fusions deterministically so command order and maxPayloadsPerHit
    // selection do not depend on activation order or hash set order.
    final sortedPairs = _activeFusions.toList(growable: false)
      ..sort((a, b) {
        final cmp = a.first.index.compareTo(b.first.index);
        return cmp != 0 ? cmp : a.second.index.compareTo(b.second.index);
      });
    final emittedLinks = <String>{};

    for (final pairKey in sortedPairs) {
      if (commands.length >= maxPayloadsPerHit) {
        break;
      }
      final partner = pairKey.partnerOf(source);
      if (partner == null) {
        continue;
      }

      final directional = FusionCatalog.directionalFor(source, partner);
      final linkKey = '${source.name}->${partner.name}';
      if (!emittedLinks.add(linkKey)) {
        continue;
      }
      final lastTrigger = _lastTriggerTimeByLink[linkKey];
      if (lastTrigger != null &&
          safeElapsed - lastTrigger + 1e-9 < directional.cooldownSeconds) {
        continue;
      }

      _lastTriggerTimeByLink[linkKey] = safeElapsed;
      _totalActivations++;
      _activationCountsByLink[linkKey] =
          (_activationCountsByLink[linkKey] ?? 0) + 1;

      final triggerDef = WeaponCatalog.definitionFor(source);
      final partnerDef = WeaponCatalog.definitionFor(partner);
      _recentChainLog.add(
        '${triggerDef.shortCode}->${partnerDef.shortCode} (${directional.name})',
      );
      if (_recentChainLog.length > maxChainLogEntries) {
        _recentChainLog.removeAt(0);
      }

      final scaledDamage = math.max(
        4.0,
        baseForScaling * directional.payloadDamageRatio,
      );

      discoveryTracker?.recordTrigger(
        pairKey: pairKey,
        triggerWeapon: source,
        payloadWeapon: partner,
        elapsedTimeSeconds: safeElapsed,
      );

      commands.add(
        PayloadSpawnCommand(
          pairKey: pairKey,
          triggerWeapon: source,
          payloadWeapon: partner,
          payloadType: directional.payloadType,
          element: partnerDef.element,
          damage: scaledDamage.isFinite ? scaledDamage : 4.0,
          originX: event.targetX,
          originY: event.targetY,
          targetEnemyId: event.targetEnemyId,
          recursionDepth: event.recursionDepth + 1,
        ),
      );
    }

    return commands;
  }
}
