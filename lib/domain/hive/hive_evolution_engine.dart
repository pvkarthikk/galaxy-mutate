import '../combat/element_type.dart';
import 'hive_config.dart';
import 'mutations.dart';
import 'telemetry_tracker.dart';

/// Immutable snapshot measuring how active Hive mutations impacted combat damage.
class MutationEffectivenessMetrics {
  /// Creates a [MutationEffectivenessMetrics].
  const MutationEffectivenessMetrics({
    required this.adaptationCount,
    required this.resistedHits,
    required this.weaknessHits,
    required this.damageMitigated,
    required this.weaknessBonusDamage,
  });

  /// Total Axis-1 and Axis-2 mutations triggered this run.
  final int adaptationCount;

  /// Number of player hits attenuated by active resistances.
  final int resistedHits;

  /// Number of player hits amplified by exploiting mutation weaknesses.
  final int weaknessHits;

  /// Cumulative raw damage blocked by Hive elemental resistances.
  final double damageMitigated;

  /// Cumulative bonus damage dealt via counter-weakness hits.
  final double weaknessBonusDamage;

  /// Net damage swing (`damageMitigated - weaknessBonusDamage`).
  double get netMitigatedDamage => damageMitigated - weaknessBonusDamage;
}

/// Live HUD model reporting Hive scan progress and active mutations.
class HiveScanState {
  /// Creates a [HiveScanState].
  const HiveScanState({
    required this.enabled,
    required this.scanProgress,
    required this.nextMutationWave,
    required this.wavesUntilNextMutation,
    required this.projectedDamageMutation,
    required this.activeDamageMutations,
    required this.activeBehavioralMutation,
  });

  /// Whether Hive mutation scanning is active.
  final bool enabled;

  /// Normalized scan progress in `[0.0, 1.0]` toward the next mutation wave.
  final double scanProgress;

  /// Next wave number scheduled to trigger a Damage Mutation.
  final int nextMutationWave;

  /// Waves remaining until [nextMutationWave].
  final int wavesUntilNextMutation;

  /// Mutation the Hive is currently projecting based on dominant damage.
  final DamageMutationId? projectedDamageMutation;

  /// Active Axis-1 Damage Mutations (FIFO-capped at `config.maxDamageMutations`).
  final List<DamageMutationId> activeDamageMutations;

  /// Active Axis-2 Behavioral Mutation, if unlocked.
  final BehavioralMutationId? activeBehavioralMutation;
}

/// Configurable 2-axis Hive evolution engine driving Damage and Behavioral
/// counter-mutations from run telemetry.
class HiveEvolutionEngine {
  /// Creates a [HiveEvolutionEngine] configured by [config].
  HiveEvolutionEngine({this.config = const HiveConfig.standard()}) {
    _scanState = _buildScanState(waveNumber: 1, projected: null);
  }

  /// Minimum cumulative player damage required before Axis-1 adaptation fires.
  static const double minDamageForAdaptation = 120.0;

  /// Minimum elemental share required for a candidate element to trigger Axis-1.
  static const double minDominantShareForAdaptation = 0.25;

  /// Minimum enemy kills required before Axis-2 behavioral adaptation activates.
  static const int minKillsForBehavioralAdaptation = 5;

  /// Lower bound preventing stacked resistances from invalidating builds.
  static const double minResistedDamageMultiplier = 0.25;

  /// Active [HiveConfig].
  HiveConfig config;
  final List<DamageMutationId> _activeDamageMutations = <DamageMutationId>[];
  BehavioralMutationId? _activeBehavioralMutation;
  late HiveScanState _scanState;
  int _lastDamageMutationWave = 0;
  int _adaptationCount = 0;
  int _resistedHits = 0;
  int _weaknessHits = 0;
  double _damageMitigated = 0.0;
  double _weaknessBonusDamage = 0.0;

  /// Unmodifiable FIFO-ordered list of active Axis-1 Damage Mutations.
  List<DamageMutationId> get activeDamageMutations =>
      List<DamageMutationId>.unmodifiable(_activeDamageMutations);

  /// Active Axis-2 Behavioral Mutation, or `null`.
  BehavioralMutationId? get activeBehavioralMutation =>
      _activeBehavioralMutation;

  /// Current [HiveScanState] for HUD display.
  HiveScanState get scanState => _scanState;

  /// Live metrics tracking resistance mitigation vs counter-weakness bonus.
  MutationEffectivenessMetrics get effectivenessMetrics =>
      MutationEffectivenessMetrics(
        adaptationCount: _adaptationCount,
        resistedHits: _resistedHits,
        weaknessHits: _weaknessHits,
        damageMitigated: _damageMitigated,
        weaknessBonusDamage: _weaknessBonusDamage,
      );

  /// Concise single-line diagnostic summary of active Hive adaptation metrics.
  String debugSummary() {
    final dmgNames = _activeDamageMutations
        .map((id) => MutationCatalog.damageSpec(id).displayName)
        .join(', ');
    final behName = _activeBehavioralMutation == null
        ? 'none'
        : MutationCatalog.behavioralSpec(_activeBehavioralMutation!)
              .displayName;
    return 'Adaptations=$_adaptationCount [Dmg: ${dmgNames.isEmpty ? "none" : dmgNames} | '
        'Beh: $behName] Mitigated=${_damageMitigated.round()} Bonus=${_weaknessBonusDamage.round()}';
  }

  /// Combined enemy movement speed multiplier from active mutation trade-offs.
  double get enemySpeedMultiplier {
    var mult = 1.0;
    for (final id in _activeDamageMutations) {
      mult *= MutationCatalog.damageSpec(id).speedMultiplier;
    }
    return mult;
  }

  /// Combined gravitational pull multiplier from active mutation trade-offs.
  double get pullForceMultiplier {
    var mult = 1.0;
    for (final id in _activeDamageMutations) {
      mult *= MutationCatalog.damageSpec(id).pullMultiplier;
    }
    return mult;
  }

  /// Combined knockback multiplier from active mutation trade-offs.
  double get knockbackMultiplier {
    var mult = 1.0;
    for (final id in _activeDamageMutations) {
      mult *= MutationCatalog.damageSpec(id).knockbackMultiplier;
    }
    return mult;
  }

  /// Evaluates telemetry at the start of [waveNumber] and triggers any due
  /// Damage or Behavioral mutations once adaptation thresholds are met.
  HiveScanState onWaveStarted(int waveNumber, TelemetryTracker telemetry) {
    if (!config.isEnabled) {
      _scanState = _buildScanState(waveNumber: waveNumber, projected: null);
      return _scanState;
    }

    final resistedElements = _activeDamageMutations
        .map((id) => MutationCatalog.damageSpec(id).resistsElement)
        .toSet();

    final cooldownElapsed =
        (waveNumber - _lastDamageMutationWave) >= config.triggerIntervalWaves;
    if (config.maxDamageMutations > 0 &&
        waveNumber >= config.triggerIntervalWaves &&
        waveNumber % config.triggerIntervalWaves == 0 &&
        cooldownElapsed &&
        telemetry.totalDamage >= minDamageForAdaptation) {
      final candidateElement =
          telemetry.dominantElement(exclude: resistedElements) ??
          telemetry.dominantElement();
      if (candidateElement != null &&
          telemetry.elementDamageShare(candidateElement) >=
              minDominantShareForAdaptation) {
        final spec = MutationCatalog.damageMutationForElement(candidateElement);
        _lastDamageMutationWave = waveNumber;
        applyDamageMutation(spec.id);
      }
    }

    if (waveNumber >= 8 &&
        config.behavioralMutationEnabled &&
        _activeBehavioralMutation == null &&
        telemetry.totalKills >= minKillsForBehavioralAdaptation) {
      _activeBehavioralMutation = _selectBehavioralMutation(telemetry);
      _adaptationCount++;
    }

    final updatedResisted = _activeDamageMutations
        .map((id) => MutationCatalog.damageSpec(id).resistsElement)
        .toSet();
    final projectedElement =
        telemetry.dominantElement(exclude: updatedResisted) ??
        telemetry.dominantElement();
    final projected = projectedElement == null
        ? null
        : MutationCatalog.damageMutationForElement(projectedElement).id;

    _scanState = _buildScanState(waveNumber: waveNumber, projected: projected);
    return _scanState;
  }

  /// Computes net damage multiplier for [element] across active Damage Mutations.
  double damageMultiplierFor(ElementType element) {
    if (_activeDamageMutations.isEmpty) {
      return 1.0;
    }
    var mult = 1.0;
    for (final id in _activeDamageMutations) {
      final spec = MutationCatalog.damageSpec(id);
      if (spec.resistsElement == element) {
        mult *= (1.0 - config.resistancePercent);
      }
      if (spec.weaknessElement == element) {
        mult *= (1.0 + config.weaknessBonusPercent);
      }
    }
    return mult.clamp(minResistedDamageMultiplier, 2.5);
  }

  /// Records pre- and post-mutation damage on a single resolved hit.
  void recordDamageOutcome({
    required ElementType element,
    required double preMutationDamage,
    required double postMutationDamage,
  }) {
    if (_activeDamageMutations.isEmpty ||
        !preMutationDamage.isFinite ||
        !postMutationDamage.isFinite ||
        preMutationDamage <= 0) {
      return;
    }
    final delta = postMutationDamage - preMutationDamage;
    if (delta < -1e-6) {
      _resistedHits++;
      _damageMitigated += -delta;
    } else if (delta > 1e-6 && isWeaknessElement(element)) {
      _weaknessHits++;
      _weaknessBonusDamage += delta;
    }
  }

  /// Whether [element] exploits the weakness of any active Damage Mutation.
  bool isWeaknessElement(ElementType element) {
    for (final id in _activeDamageMutations) {
      if (MutationCatalog.damageSpec(id).weaknessElement == element) {
        return true;
      }
    }
    return false;
  }

  /// Applies [id] respecting FIFO replacement at `config.maxDamageMutations`.
  void applyDamageMutation(DamageMutationId id) {
    if (config.maxDamageMutations <= 0) {
      return;
    }
    if (_activeDamageMutations.contains(id)) {
      return;
    }
    while (_activeDamageMutations.length >= config.maxDamageMutations) {
      _activeDamageMutations.removeAt(0);
    }
    _activeDamageMutations.add(id);
    _adaptationCount++;
    _scanState = _buildScanState(
      waveNumber: _scanState.nextMutationWave,
      projected: _scanState.projectedDamageMutation,
    );
  }

  /// Toggles Damage Mutation [id] on/off (used by God Mode / tests).
  void toggleDamageMutation(DamageMutationId id) {
    if (_activeDamageMutations.remove(id)) {
      _scanState = _buildScanState(
        waveNumber: _scanState.nextMutationWave,
        projected: _scanState.projectedDamageMutation,
      );
      return;
    }
    if (config.maxDamageMutations <= 0) {
      config = config.copyWith(maxDamageMutations: 2);
    }
    applyDamageMutation(id);
  }

  /// Directly sets or clears the active Behavioral Mutation.
  void setBehavioralMutation(BehavioralMutationId? id) {
    _activeBehavioralMutation = id;
    _scanState = _buildScanState(
      waveNumber: _scanState.nextMutationWave,
      projected: _scanState.projectedDamageMutation,
    );
  }

  /// Updates [config] and resets active mutations cleanly.
  void updateConfig(HiveConfig nextConfig) {
    config = nextConfig;
    reset();
  }

  /// Clears active mutations, metrics, and resets scan state back to Wave 1.
  void reset() {
    _activeDamageMutations.clear();
    _activeBehavioralMutation = null;
    _lastDamageMutationWave = 0;
    _adaptationCount = 0;
    _resistedHits = 0;
    _weaknessHits = 0;
    _damageMitigated = 0.0;
    _weaknessBonusDamage = 0.0;
    _scanState = _buildScanState(waveNumber: 1, projected: null);
  }

  BehavioralMutationId _selectBehavioralMutation(TelemetryTracker telemetry) {
    if (telemetry.top40KillRatio >= 0.55) {
      return BehavioralMutationId.voidBlinkers;
    }
    if (telemetry.singleWeaponCardRatio >= 0.55) {
      return BehavioralMutationId.empDisruptors;
    }
    if (telemetry.controlCoverage < 0.20 ||
        telemetry.focusTargetUsage >= 0.35) {
      return BehavioralMutationId.cloakedStalkers;
    }
    return BehavioralMutationId.acidSpitters;
  }

  HiveScanState _buildScanState({
    required int waveNumber,
    required DamageMutationId? projected,
  }) {
    if (!config.isEnabled || config.maxDamageMutations <= 0) {
      return HiveScanState(
        enabled: config.isEnabled,
        scanProgress: 0.0,
        nextMutationWave: 0,
        wavesUntilNextMutation: 0,
        projectedDamageMutation: null,
        activeDamageMutations: activeDamageMutations,
        activeBehavioralMutation: _activeBehavioralMutation,
      );
    }

    final interval = config.triggerIntervalWaves;
    final mod = waveNumber % interval;
    final wavesUntil = mod == 0 ? interval : interval - mod;
    final nextWave = waveNumber + wavesUntil;
    final progress = (waveNumber >= interval && mod == 0)
        ? 1.0
        : (mod / interval).clamp(0.0, 1.0);

    return HiveScanState(
      enabled: true,
      scanProgress: progress,
      nextMutationWave: nextWave,
      wavesUntilNextMutation: wavesUntil,
      projectedDamageMutation: projected,
      activeDamageMutations: activeDamageMutations,
      activeBehavioralMutation: _activeBehavioralMutation,
    );
  }
}
