import 'dart:math' as math;

import 'player_profile.dart';
import 'stage_catalog.dart';

/// Pure-Dart schema migration and safe JSON extraction helpers for
/// [PlayerProfile] saves.
abstract final class SaveSchemaMigrator {
  /// Validates and migrates raw JSON save maps up to
  /// [PlayerProfile.currentSchemaVersion].
  ///
  /// Throws [FormatException] when `schemaVersion` is missing, non-numeric,
  /// `< 1`, or newer than [PlayerProfile.currentSchemaVersion].
  static Map<String, Object?> migrate(Map<String, Object?> raw) {
    final version = safeInt(raw['schemaVersion'], fallback: -1);
    if (version < 1 || version > PlayerProfile.currentSchemaVersion) {
      throw FormatException('Unsupported save schemaVersion: $version');
    }

    var working = Map<String, Object?>.from(raw);
    if (version == 1) {
      working = _migrateV1ToV2(working);
    }
    if (version <= 2) {
      working = _migrateV2ToV3(working);
    }
    return working;
  }

  static Map<String, Object?> _migrateV2ToV3(Map<String, Object?> v2) {
    final migrated = Map<String, Object?>.from(v2);
    migrated['schemaVersion'] = 3;
    if (safeStringMap(migrated['analytics']) == null) {
      migrated['analytics'] = <String, Object?>{};
    }
    return migrated;
  }

  static Map<String, Object?> _migrateV1ToV2(Map<String, Object?> v1) {
    final migrated = Map<String, Object?>.from(v1);
    migrated['schemaVersion'] = 2;

    final highestRaw = safeInt(
      migrated['highestStageUnlocked'],
      fallback: 1,
    ).clamp(1, StageCatalog.totalStages);

    var maxCleared = 0;
    final rawCleared = migrated['clearedStages'];
    if (rawCleared is List<Object?>) {
      for (final item in rawCleared) {
        final s = safeInt(item, fallback: 0);
        if (s >= 1 && s <= StageCatalog.totalStages && s > maxCleared) {
          maxCleared = s;
        }
      }
    }

    final minUnlockedFromCleared = maxCleared > 0
        ? math.min(StageCatalog.totalStages, maxCleared + 1)
        : 1;
    migrated['highestStageUnlocked'] = math.max(
      highestRaw,
      minUnlockedFromCleared,
    );

    final totalRuns = math.max(
      0,
      safeInt(migrated['totalRunsPlayed'], fallback: 0),
    );
    final totalWins = math.max(
      0,
      safeInt(migrated['totalVictories'], fallback: 0),
    );
    migrated['totalRunsPlayed'] = math.max(totalRuns, totalWins);
    migrated['totalVictories'] = math.min(
      totalWins,
      math.max(totalRuns, totalWins),
    );

    return migrated;
  }

  /// Safely extracts an integer from [value], returning [fallback] on wrong or
  /// non-finite values instead of throwing [TypeError].
  static int safeInt(Object? value, {required int fallback}) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.isFinite ? value.toInt() : fallback;
    }
    return fallback;
  }

  /// Safely extracts a finite double from [value], returning [fallback] if
  /// missing, non-numeric, or non-finite.
  static double safeDouble(Object? value, {required double fallback}) {
    if (value is num) {
      final d = value.toDouble();
      return d.isFinite ? d : fallback;
    }
    return fallback;
  }

  /// Safely extracts a boolean from [value], returning [fallback] otherwise.
  static bool safeBool(Object? value, {required bool fallback}) {
    return value is bool ? value : fallback;
  }

  /// Safely extracts a string from [value], returning `null` otherwise.
  static String? safeString(Object? value) {
    return value is String ? value : null;
  }

  /// Safely converts an untyped map to a `Map<String, Object?>`.
  static Map<String, Object?>? safeStringMap(Object? value) {
    if (value is! Map<Object?, Object?>) {
      return null;
    }
    return <String, Object?>{
      for (final entry in value.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }
}
