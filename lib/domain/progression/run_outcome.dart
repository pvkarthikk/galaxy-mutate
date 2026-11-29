import '../synergy/fusion_models.dart';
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

  /// Total Scrap credited to the player profile.
  int get totalScrapAwarded =>
      runScrapEarned + (isVictory ? clearBonusScrap : 0);

  /// Total Blueprints credited to the player profile.
  int get totalBlueprintsAwarded =>
      runBlueprintsEarned + (isVictory ? clearBonusBlueprints : 0);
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
  }) {
    final stage = StageCatalog.stageFor(stageNumber);
    final clearScrap = isVictory ? stage.clearBonusScrap : 0;
    final clearBlueprints = isVictory ? stage.clearBonusBlueprints : 0;
    final newlyDiscovered = runDiscoveredFusions
        .where((pair) => !previouslyDiscoveredFusions.contains(pair))
        .toSet();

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
