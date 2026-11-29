import '../combat/element_type.dart';
import '../hive/mutations.dart';
import '../hive/telemetry_tracker.dart';
import '../synergy/fusion_models.dart';
import '../weapons/weapon_id.dart';
import 'stage_catalog.dart';

/// Immutable summary produced at the end of a combat run (victory or defeat).
class RunOutcomeSummary {
  /// Creates a [RunOutcomeSummary].
  const RunOutcomeSummary({
    required this.stageNumber,
    required this.isVictory,
    required this.waveReached,
    required this.enemiesDefeated,
    required this.runScrapEarned,
    required this.clearBonusScrap,
    required this.runBlueprintsEarned,
    required this.clearBonusBlueprints,
    required this.allRunDiscoveredFusions,
    required this.newlyDiscoveredFusions,
    this.damageByElement = const <ElementType, double>{},
    this.totalDamageDealt = 0.0,
    this.triggeredDamageMutations = const <DamageMutationId>[],
    this.triggeredBehavioralMutation,
    this.telemetrySnapshot,
    this.runDurationSeconds = 0.0,
    this.reactionTriggers = 0,
    this.fusionActivations = 0,
    this.damageMitigatedByMutations = 0.0,
    this.weaknessBonusDamage = 0.0,
    this.equippedWeapons = const <WeaponId>{},
    this.dailyChallengeDateKey,
  });

  /// Stage played in this run (`1..15`).
  final int stageNumber;

  /// Whether Wave 15 Stage Boss was cleared (`true`) or Dome breached (`false`).
  final bool isVictory;

  /// Furthest wave reached (`1..15`).
  final int waveReached;

  /// Total enemies destroyed during the run.
  final int enemiesDefeated;

  /// Scrap looted during the run (100% kept even on defeat).
  final int runScrapEarned;

  /// Stage-clear bonus Scrap (0 on defeat).
  final int clearBonusScrap;

  /// Blueprints looted during the run (100% kept even on defeat).
  final int runBlueprintsEarned;

  /// Stage-clear bonus Blueprints (0 on defeat).
  final int clearBonusBlueprints;

  /// Full set of unique fusions triggered/known in this run.
  final Set<WeaponPairKey> allRunDiscoveredFusions;

  /// New fusion pairs unlocked in the Codex by this run.
  final Set<WeaponPairKey> newlyDiscoveredFusions;

  /// Total combat damage attributed to each [ElementType].
  final Map<ElementType, double> damageByElement;

  /// Sum of damage dealt across all elements during the run.
  final double totalDamageDealt;

  /// Active Axis-1 Damage Mutations triggered during the run.
  final List<DamageMutationId> triggeredDamageMutations;

  /// Active Axis-2 Behavioral Mutation triggered during the run, if any.
  final BehavioralMutationId? triggeredBehavioralMutation;

  /// Complete end-of-run telemetry snapshot, if captured.
  final TelemetrySnapshot? telemetrySnapshot;

  /// Active combat run duration in seconds.
  final double runDurationSeconds;

  /// Total cross-element reactions triggered during the run.
  final int reactionTriggers;

  /// Total Layer-2 donated mini-payload activations during the run.
  final int fusionActivations;

  /// Total player damage mitigated by Hive resistances during the run.
  final double damageMitigatedByMutations;

  /// Total bonus damage dealt by exploiting Hive mutation weaknesses.
  final double weaknessBonusDamage;

  /// Distinct turret weapons equipped during the run.
  final Set<WeaponId> equippedWeapons;

  /// Daily Seeded Challenge `YYYY-MM-DD` date key, or `null` for normal runs.
  final String? dailyChallengeDateKey;

  /// Total Scrap credited to the player profile.
  int get totalScrapAwarded =>
      runScrapEarned + (isVictory ? clearBonusScrap : 0);

  /// Total Blueprints credited to the player profile.
  int get totalBlueprintsAwarded =>
      runBlueprintsEarned + (isVictory ? clearBonusBlueprints : 0);

  /// Normalized damage share in `[0.0, 1.0]` for [element].
  double damageShareFor(ElementType element) {
    if (totalDamageDealt <= 0) {
      return 0.0;
    }
    return ((damageByElement[element] ?? 0.0) / totalDamageDealt).clamp(
      0.0,
      1.0,
    );
  }
}

/// Pure economy helpers computing end-of-run rewards & 0–2 run curves.
abstract final class ProgressionEconomy {
  /// Builds a [RunOutcomeSummary] guaranteeing 100% Scrap & Blueprint
  /// retention on defeat plus clear bonuses on victory.
  static RunOutcomeSummary buildRunOutcome({
    required int stageNumber,
    required bool isVictory,
    required int waveReached,
    required int enemiesDefeated,
    required int runScrapEarned,
    required int runBlueprintsEarned,
    required Set<WeaponPairKey> runDiscoveredFusions,
    Set<WeaponPairKey> previouslyDiscoveredFusions = const <WeaponPairKey>{},
    TelemetrySnapshot? telemetrySnapshot,
    List<DamageMutationId> triggeredDamageMutations =
        const <DamageMutationId>[],
    BehavioralMutationId? triggeredBehavioralMutation,
    double runDurationSeconds = 0.0,
    int reactionTriggers = 0,
    int fusionActivations = 0,
    double damageMitigatedByMutations = 0.0,
    double weaknessBonusDamage = 0.0,
    Set<WeaponId> equippedWeapons = const <WeaponId>{},
    String? dailyChallengeDateKey,
  }) {
    final stage = StageCatalog.stageFor(stageNumber);
    final clearScrap = isVictory ? stage.clearBonusScrap : 0;
    final clearBlueprints = isVictory ? stage.clearBonusBlueprints : 0;
    final newlyDiscovered = runDiscoveredFusions
        .where((pair) => !previouslyDiscoveredFusions.contains(pair))
        .toSet();

    final dmgMap = telemetrySnapshot != null
        ? telemetrySnapshot.damageByElement
        : const <ElementType, double>{};
    final totalDmg = telemetrySnapshot?.totalDamage ?? 0.0;

    return RunOutcomeSummary(
      stageNumber: stage.stageNumber,
      isVictory: isVictory,
      waveReached: waveReached.clamp(1, 15),
      enemiesDefeated: enemiesDefeated < 0 ? 0 : enemiesDefeated,
      runScrapEarned: runScrapEarned < 0 ? 0 : runScrapEarned,
      clearBonusScrap: clearScrap,
      runBlueprintsEarned: runBlueprintsEarned < 0 ? 0 : runBlueprintsEarned,
      clearBonusBlueprints: clearBlueprints,
      allRunDiscoveredFusions: Set<WeaponPairKey>.unmodifiable(
        runDiscoveredFusions,
      ),
      newlyDiscoveredFusions: Set<WeaponPairKey>.unmodifiable(newlyDiscovered),
      damageByElement: Map<ElementType, double>.unmodifiable(dmgMap),
      totalDamageDealt: totalDmg,
      triggeredDamageMutations: List<DamageMutationId>.unmodifiable(
        triggeredDamageMutations,
      ),
      triggeredBehavioralMutation: triggeredBehavioralMutation,
      telemetrySnapshot: telemetrySnapshot,
      runDurationSeconds: runDurationSeconds.isFinite && runDurationSeconds > 0
          ? runDurationSeconds
          : 0.0,
      reactionTriggers: reactionTriggers < 0 ? 0 : reactionTriggers,
      fusionActivations: fusionActivations < 0 ? 0 : fusionActivations,
      damageMitigatedByMutations:
          damageMitigatedByMutations.isFinite && damageMitigatedByMutations > 0
          ? damageMitigatedByMutations
          : 0.0,
      weaknessBonusDamage:
          weaknessBonusDamage.isFinite && weaknessBonusDamage > 0
          ? weaknessBonusDamage
          : 0.0,
      equippedWeapons: Set<WeaponId>.unmodifiable(equippedWeapons),
      dailyChallengeDateKey: dailyChallengeDateKey,
    );
  }

  /// Estimates Scrap earned from waves `1..waveReached` on [stageNumber].
  static int estimateScrapThroughWave({
    required int stageNumber,
    required int waveReached,
    double scrapMultiplier = 1.0,
  }) {
    final stage = StageCatalog.stageFor(stageNumber);
    final cappedWave = waveReached.clamp(0, 15);
    if (cappedWave == 0) {
      return 0;
    }

    final totalMultiplier = stage.scrapMultiplier * scrapMultiplier;
    var total = 0;
    // Matches StageWaveCatalog group counts & EnemyArchetypeCatalog rewards.
    for (var wave = 1; wave <= cappedWave; wave++) {
      final (
        swarmerCount,
        flankerCount,
        bruiserCount,
        miniBossCount,
        bossCount,
      ) = switch (wave) {
        1 => (5, 0, 0, 0, 0),
        2 => (5, 2, 0, 0, 0),
        3 => (6, 0, 2, 0, 0),
        4 => (6, 3, 2, 0, 0),
        5 => (5, 2, 0, 1, 0),
        10 => (0, 4, 3, 1, 0),
        15 => (8, 0, 3, 0, 1),
        _ => (
          6 + (wave ~/ 2),
          2 + (wave ~/ 3),
          2 + (wave >= 8 ? (wave - 6) ~/ 2 : 0),
          0,
          0,
        ),
      };
      total += swarmerCount * (2 * totalMultiplier).round();
      total += flankerCount * (3 * totalMultiplier).round();
      total += bruiserCount * (5 * totalMultiplier).round();
      total += miniBossCount * (18 * totalMultiplier).round();
      total += bossCount * (50 * totalMultiplier).round();
    }
    return total;
  }
}
