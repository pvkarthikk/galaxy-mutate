import 'dart:math' as math;

import '../weapons/weapon_id.dart';
import 'run_outcome.dart';
import 'save_schema_migrator.dart';
import 'stage_catalog.dart';

/// Immutable summary of one completed or terminated combat run in local history.
class RunHistoryEntry {
  /// Creates a [RunHistoryEntry].
  const RunHistoryEntry({
    required this.stageNumber,
    required this.isVictory,
    required this.waveReached,
    required this.enemiesDefeated,
    required this.runDurationSeconds,
    required this.reactionTriggers,
    required this.fusionActivations,
    required this.scrapEarned,
    this.dailyChallengeDateKey,
  });

  /// Stage index (`1..15`).
  final int stageNumber;

  /// Whether Wave 15 Stage Boss was cleared (`true`) or Fortress Dome fell.
  final bool isVictory;

  /// Furthest wave reached (`1..15`).
  final int waveReached;

  /// Total enemies defeated during the run.
  final int enemiesDefeated;

  /// Active combat time elapsed in seconds.
  final double runDurationSeconds;

  /// Total Layer-1 Element Reactions triggered.
  final int reactionTriggers;

  /// Total Layer-2 Fusions triggered.
  final int fusionActivations;

  /// Total Scrap earned from the run.
  final int scrapEarned;

  /// Daily Seeded Challenge `YYYY-MM-DD` date key, or `null` for standard runs.
  final String? dailyChallengeDateKey;

  /// Parses a [RunHistoryEntry] from serialized JSON with strict sanitization.
  factory RunHistoryEntry.fromJson(Map<String, Object?> json) {
    final stage = SaveSchemaMigrator.safeInt(
      json['stageNumber'],
      fallback: 1,
    ).clamp(1, StageCatalog.totalStages);
    final wave = SaveSchemaMigrator.safeInt(
      json['waveReached'],
      fallback: 1,
    ).clamp(1, 15);
    final duration = SaveSchemaMigrator.safeDouble(
      json['runDurationSeconds'],
      fallback: 0.0,
    );
    final rawDaily = SaveSchemaMigrator.safeString(
      json['dailyChallengeDateKey'],
    );
    return RunHistoryEntry(
      stageNumber: stage,
      isVictory: SaveSchemaMigrator.safeBool(
        json['isVictory'],
        fallback: false,
      ),
      waveReached: wave,
      enemiesDefeated: math.max(
        0,
        SaveSchemaMigrator.safeInt(json['enemiesDefeated'], fallback: 0),
      ),
      runDurationSeconds: duration < 0 ? 0.0 : duration,
      reactionTriggers: math.max(
        0,
        SaveSchemaMigrator.safeInt(json['reactionTriggers'], fallback: 0),
      ),
      fusionActivations: math.max(
        0,
        SaveSchemaMigrator.safeInt(json['fusionActivations'], fallback: 0),
      ),
      scrapEarned: math.max(
        0,
        SaveSchemaMigrator.safeInt(json['scrapEarned'], fallback: 0),
      ),
      dailyChallengeDateKey: (rawDaily == null || rawDaily.isEmpty)
          ? null
          : rawDaily,
    );
  }

  /// Serializes this history entry to JSON.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'stageNumber': stageNumber,
      'isVictory': isVictory,
      'waveReached': waveReached,
      'enemiesDefeated': enemiesDefeated,
      'runDurationSeconds': runDurationSeconds,
      'reactionTriggers': reactionTriggers,
      'fusionActivations': fusionActivations,
      'scrapEarned': scrapEarned,
      if (dailyChallengeDateKey != null)
        'dailyChallengeDateKey': dailyChallengeDateKey,
    };
  }
}

/// Offline-only lifetime gameplay analytics, weapon usage, and recent history.
class OfflineAnalyticsStats {
  /// Creates an [OfflineAnalyticsStats] snapshot.
  OfflineAnalyticsStats({
    this.totalEnemiesDefeated = 0,
    this.totalReactionsTriggered = 0,
    this.totalFusionsActivated = 0,
    this.totalCombatSeconds = 0.0,
    this.totalDamageMitigated = 0.0,
    this.totalWeaknessBonusDamage = 0.0,
    Map<WeaponId, int> weaponRunCounts = const <WeaponId, int>{},
    List<RunHistoryEntry> recentRuns = const <RunHistoryEntry>[],
    Set<String> completedDailyDates = const <String>{},
  }) : weaponRunCounts = Map<WeaponId, int>.unmodifiable(weaponRunCounts),
       recentRuns = List<RunHistoryEntry>.unmodifiable(
         recentRuns.take(maxRecentRuns),
       ),
       completedDailyDates = Set<String>.unmodifiable(completedDailyDates);

  /// Empty baseline analytics state for fresh profiles or v1/v2 migrations.
  factory OfflineAnalyticsStats.empty() => OfflineAnalyticsStats();

  /// Maximum number of recent run history entries retained on disk.
  static const int maxRecentRuns = 10;

  /// Cumulative enemies destroyed across all persisted runs.
  final int totalEnemiesDefeated;

  /// Cumulative Layer-1 cross-element reactions triggered.
  final int totalReactionsTriggered;

  /// Cumulative Layer-2 donated mini-payload activations.
  final int totalFusionsActivated;

  /// Cumulative active combat time in seconds.
  final double totalCombatSeconds;

  /// Cumulative player damage mitigated by Hive resistances.
  final double totalDamageMitigated;

  /// Cumulative bonus damage dealt against Hive mutation weaknesses.
  final double totalWeaknessBonusDamage;

  /// Count of runs in which each [WeaponId] was equipped.
  final Map<WeaponId, int> weaponRunCounts;

  /// Up to [maxRecentRuns] newest run records, ordered newest first.
  final List<RunHistoryEntry> recentRuns;

  /// `YYYY-MM-DD` date keys for cleared Daily Seeded Challenges.
  final Set<String> completedDailyDates;

  /// Most-used [WeaponId] across persisted runs, or `null` if none recorded.
  WeaponId? get favoriteWeapon {
    WeaponId? best;
    var bestCount = 0;
    for (final weapon in WeaponId.values) {
      final count = weaponRunCounts[weapon] ?? 0;
      if (count > bestCount) {
        bestCount = count;
        best = weapon;
      }
    }
    return best;
  }

  /// Safely deserializes [OfflineAnalyticsStats] from nullable JSON.
  factory OfflineAnalyticsStats.fromJson(Map<String, Object?>? json) {
    if (json == null) {
      return OfflineAnalyticsStats.empty();
    }

    final weaponCounts = <WeaponId, int>{};
    final rawWeapons = SaveSchemaMigrator.safeStringMap(
      json['weaponRunCounts'],
    );
    if (rawWeapons != null) {
      for (final weapon in WeaponId.values) {
        final count = SaveSchemaMigrator.safeInt(
          rawWeapons[weapon.name],
          fallback: 0,
        );
        if (count > 0) {
          weaponCounts[weapon] = count;
        }
      }
    }

    final history = <RunHistoryEntry>[];
    final rawHistory = json['recentRuns'];
    if (rawHistory is List<Object?>) {
      for (final item in rawHistory) {
        if (history.length >= maxRecentRuns) {
          break;
        }
        final entryMap = SaveSchemaMigrator.safeStringMap(item);
        if (entryMap != null) {
          history.add(RunHistoryEntry.fromJson(entryMap));
        }
      }
    }

    final dailies = <String>{};
    final rawDailies = json['completedDailyDates'];
    if (rawDailies is List<Object?>) {
      for (final item in rawDailies) {
        final dateKey = SaveSchemaMigrator.safeString(item);
        if (dateKey != null && dateKey.isNotEmpty) {
          dailies.add(dateKey);
        }
      }
    }

    final combatSeconds = SaveSchemaMigrator.safeDouble(
      json['totalCombatSeconds'],
      fallback: 0.0,
    );
    final mitigated = SaveSchemaMigrator.safeDouble(
      json['totalDamageMitigated'],
      fallback: 0.0,
    );
    final weaknessBonus = SaveSchemaMigrator.safeDouble(
      json['totalWeaknessBonusDamage'],
      fallback: 0.0,
    );

    return OfflineAnalyticsStats(
      totalEnemiesDefeated: math.max(
        0,
        SaveSchemaMigrator.safeInt(json['totalEnemiesDefeated'], fallback: 0),
      ),
      totalReactionsTriggered: math.max(
        0,
        SaveSchemaMigrator.safeInt(
          json['totalReactionsTriggered'],
          fallback: 0,
        ),
      ),
      totalFusionsActivated: math.max(
        0,
        SaveSchemaMigrator.safeInt(json['totalFusionsActivated'], fallback: 0),
      ),
      totalCombatSeconds: combatSeconds < 0 ? 0.0 : combatSeconds,
      totalDamageMitigated: mitigated < 0 ? 0.0 : mitigated,
      totalWeaknessBonusDamage: weaknessBonus < 0 ? 0.0 : weaknessBonus,
      weaponRunCounts: weaponCounts,
      recentRuns: history,
      completedDailyDates: dailies,
    );
  }

  /// Records a completed or ended run [outcome] into a new immutable snapshot.
  OfflineAnalyticsStats recordRun(RunOutcomeSummary outcome) {
    final nextCounts = Map<WeaponId, int>.from(weaponRunCounts);
    for (final weapon in outcome.equippedWeapons) {
      nextCounts[weapon] = (nextCounts[weapon] ?? 0) + 1;
    }

    final entry = RunHistoryEntry(
      stageNumber: outcome.stageNumber,
      isVictory: outcome.isVictory,
      waveReached: outcome.waveReached,
      enemiesDefeated: math.max(0, outcome.enemiesDefeated),
      runDurationSeconds:
          outcome.runDurationSeconds.isFinite && outcome.runDurationSeconds > 0
          ? outcome.runDurationSeconds
          : 0.0,
      reactionTriggers: math.max(0, outcome.reactionTriggers),
      fusionActivations: math.max(0, outcome.fusionActivations),
      scrapEarned: math.max(0, outcome.totalScrapAwarded),
      dailyChallengeDateKey: outcome.dailyChallengeDateKey,
    );

    final nextHistory = <RunHistoryEntry>[
      entry,
      ...recentRuns,
    ].take(maxRecentRuns).toList(growable: false);

    final nextDailies = Set<String>.from(completedDailyDates);
    final dailyKey = outcome.dailyChallengeDateKey;
    if (outcome.isVictory && dailyKey != null && dailyKey.isNotEmpty) {
      nextDailies.add(dailyKey);
    }

    return OfflineAnalyticsStats(
      totalEnemiesDefeated:
          totalEnemiesDefeated + math.max(0, outcome.enemiesDefeated),
      totalReactionsTriggered:
          totalReactionsTriggered + math.max(0, outcome.reactionTriggers),
      totalFusionsActivated:
          totalFusionsActivated + math.max(0, outcome.fusionActivations),
      totalCombatSeconds:
          totalCombatSeconds +
          (outcome.runDurationSeconds.isFinite && outcome.runDurationSeconds > 0
              ? outcome.runDurationSeconds
              : 0.0),
      totalDamageMitigated:
          totalDamageMitigated +
          (outcome.damageMitigatedByMutations.isFinite &&
                  outcome.damageMitigatedByMutations > 0
              ? outcome.damageMitigatedByMutations
              : 0.0),
      totalWeaknessBonusDamage:
          totalWeaknessBonusDamage +
          (outcome.weaknessBonusDamage.isFinite &&
                  outcome.weaknessBonusDamage > 0
              ? outcome.weaknessBonusDamage
              : 0.0),
      weaponRunCounts: nextCounts,
      recentRuns: nextHistory,
      completedDailyDates: nextDailies,
    );
  }

  /// Returns an independent deep clone with copied collections.
  OfflineAnalyticsStats deepCopy() {
    return OfflineAnalyticsStats(
      totalEnemiesDefeated: totalEnemiesDefeated,
      totalReactionsTriggered: totalReactionsTriggered,
      totalFusionsActivated: totalFusionsActivated,
      totalCombatSeconds: totalCombatSeconds,
      totalDamageMitigated: totalDamageMitigated,
      totalWeaknessBonusDamage: totalWeaknessBonusDamage,
      weaponRunCounts: Map<WeaponId, int>.from(weaponRunCounts),
      recentRuns: List<RunHistoryEntry>.from(recentRuns),
      completedDailyDates: Set<String>.from(completedDailyDates),
    );
  }

  /// Serializes all analytics counters and recent history into JSON.
  Map<String, Object?> toJson() {
    final sortedWeapons = <String, int>{
      for (final weapon in WeaponId.values)
        if ((weaponRunCounts[weapon] ?? 0) > 0)
          weapon.name: weaponRunCounts[weapon]!,
    };
    final sortedDailies = completedDailyDates.toList()..sort();

    return <String, Object?>{
      'totalEnemiesDefeated': totalEnemiesDefeated,
      'totalReactionsTriggered': totalReactionsTriggered,
      'totalFusionsActivated': totalFusionsActivated,
      'totalCombatSeconds': totalCombatSeconds,
      'totalDamageMitigated': totalDamageMitigated,
      'totalWeaknessBonusDamage': totalWeaknessBonusDamage,
      'weaponRunCounts': sortedWeapons,
      'recentRuns': recentRuns.map((e) => e.toJson()).toList(growable: false),
      'completedDailyDates': sortedDailies,
    };
  }
}
