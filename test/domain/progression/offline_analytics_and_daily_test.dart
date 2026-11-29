import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/local_json_save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/progression/daily_challenge.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/progression/offline_stats.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/progression/run_outcome.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('Daily Seeded Challenge & Offline Analytics (P3)', () {
    test('DailyChallengeCatalog generates deterministic seeds, distinct 6-day rotations, and scaled modifiers', () {
      final baseDate = DateTime(2026, 11, 29);
      final first = DailyChallengeCatalog.forDate(baseDate);
      final second = DailyChallengeCatalog.forDate(DateTime(2026, 11, 29));

      expect(first.dateKey, equals('2026-11-29'));
      expect(first.seed, equals(20261129));
      expect(second.seed, equals(first.seed));
      expect(second.title, equals(first.title));
      expect(second.stageNumber, equals(first.stageNumber));

      final seenTitles = <String>{};
      for (var offset = 0; offset < 6; offset++) {
        final spec = DailyChallengeCatalog.forDate(
          baseDate.add(Duration(days: offset)),
        );
        expect(spec.stageNumber, inInclusiveRange(1, 8));
        expect(spec.starterLoadout, hasLength(2));
        for (final slot in spec.starterLoadout.values) {
          expect(slot.level, equals(2));
        }
        seenTitles.add(spec.title);
      }
      expect(seenTitles, hasLength(6));

      final baseModifiers = RunModifiers.fromProfile(PlayerProfile.initial());
      expect(baseModifiers.unlockedWeapons, isNotNull);

      final challenged = first.applyTo(baseModifiers);
      expect(challenged.unlockedWeapons, isNull);
      expect(
        challenged.reactionDamageMultiplier,
        closeTo(
          baseModifiers.reactionDamageMultiplier *
              first.reactionDamageMultiplier,
          1e-9,
        ),
      );
      expect(
        challenged.scrapEarnedMultiplier,
        closeTo(
          baseModifiers.scrapEarnedMultiplier * first.scrapBonusMultiplier,
          1e-9,
        ),
      );
    });

    test('OfflineAnalyticsStats records weapon usage, recent history cap (10), daily completion, and sanitizes bad JSON', () {
      var stats = OfflineAnalyticsStats.empty();
      expect(stats.favoriteWeapon, isNull);

      for (var i = 1; i <= 12; i++) {
        stats = stats.recordRun(
          RunOutcomeSummary(
            stageNumber: ((i - 1) % 5) + 1,
            isVictory: i.isEven,
            waveReached: i.isEven ? 15 : 7,
            enemiesDefeated: 20 + i,
            runScrapEarned: 40,
            clearBonusScrap: i.isEven ? 60 : 0,
            runBlueprintsEarned: 0,
            clearBonusBlueprints: i.isEven ? 2 : 0,
            allRunDiscoveredFusions: const <WeaponPairKey>{},
            newlyDiscoveredFusions: const <WeaponPairKey>{},
            runDurationSeconds: 60.0 + i,
            reactionTriggers: 5,
            fusionActivations: 3,
            damageMitigatedByMutations: 50.0,
            weaknessBonusDamage: 80.0,
            equippedWeapons: <WeaponId>{
              WeaponId.teslaCoil,
              if (i <= 3) WeaponId.aeroShotgun,
            },
            dailyChallengeDateKey: i == 12 ? '2026-11-29' : null,
          ),
        );
      }

      expect(stats.recentRuns, hasLength(OfflineAnalyticsStats.maxRecentRuns));
      expect(stats.recentRuns.first.dailyChallengeDateKey, '2026-11-29');
      expect(stats.recentRuns.first.enemiesDefeated, equals(32));
      expect(stats.favoriteWeapon, equals(WeaponId.teslaCoil));
      expect(stats.weaponRunCounts[WeaponId.teslaCoil], equals(12));
      expect(stats.weaponRunCounts[WeaponId.aeroShotgun], equals(3));
      expect(stats.completedDailyDates, equals(<String>{'2026-11-29'}));
      expect(stats.totalReactionsTriggered, equals(60));
      expect(stats.totalFusionsActivated, equals(36));

      // Defeat on daily challenge does NOT mark daily date complete.
      final afterDefeat = stats.recordRun(
        const RunOutcomeSummary(
          stageNumber: 2,
          isVictory: false,
          waveReached: 8,
          enemiesDefeated: 10,
          runScrapEarned: 20,
          clearBonusScrap: 0,
          runBlueprintsEarned: 0,
          clearBonusBlueprints: 0,
          allRunDiscoveredFusions: <WeaponPairKey>{},
          newlyDiscoveredFusions: <WeaponPairKey>{},
          dailyChallengeDateKey: '2026-11-30',
        ),
      );
      expect(afterDefeat.completedDailyDates, isNot(contains('2026-11-30')));

      final malformed = OfflineAnalyticsStats.fromJson(<String, Object?>{
        'totalEnemiesDefeated': -99,
        'totalReactionsTriggered': 'nan',
        'totalCombatSeconds': double.infinity,
        'weaponRunCounts': <String, Object?>{
          'bogusWeapon': 99,
          'prismLaser': 4,
          'hivePod': -3,
        },
        'recentRuns': <Object?>[
          'not_a_map',
          <String, Object?>{'stageNumber': 999, 'enemiesDefeated': -5},
        ],
        'completedDailyDates': <Object?>[123, '', '2026-11-29'],
      });
      expect(malformed.totalEnemiesDefeated, equals(0));
      expect(malformed.totalCombatSeconds, equals(0.0));
      expect(malformed.favoriteWeapon, equals(WeaponId.prismLaser));
      expect(malformed.recentRuns, hasLength(1));
      expect(malformed.recentRuns.single.stageNumber, equals(15));
      expect(malformed.completedDailyDates, equals(<String>{'2026-11-29'}));
    });

    test('migrates v1 and v2 disk saves to v3 with empty analytics and isolates God Mode runs', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aegis_p8_analytics_test_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = LocalJsonSaveRepository(
        directoryProvider: () async => tempDir,
      );
      final file = await repo.resolveSaveFile();
      await file.parent.create(recursive: true);

      await file.writeAsString(
        jsonEncode(<String, Object?>{
          'schemaVersion': 2,
          'scrap': 210,
          'blueprints': 4,
          'highestStageUnlocked': 3,
          'clearedStages': <int>[1, 2],
          'selectedStage': 2,
          'totalRunsPlayed': 2,
          'totalVictories': 2,
        }),
        flush: true,
      );

      final controller = SessionController(diskRepository: repo);
      await controller.initialize();
      expect(
        controller.profile.schemaVersion,
        equals(PlayerProfile.currentSchemaVersion),
      );
      expect(controller.profile.scrap, equals(210));
      expect(controller.profile.analytics.recentRuns, isEmpty);

      await controller.enterGodMode();
      await controller.recordRunOutcome(
        const RunOutcomeSummary(
          stageNumber: 5,
          isVictory: true,
          waveReached: 15,
          enemiesDefeated: 200,
          runScrapEarned: 500,
          clearBonusScrap: 200,
          runBlueprintsEarned: 1,
          clearBonusBlueprints: 2,
          allRunDiscoveredFusions: <WeaponPairKey>{},
          newlyDiscoveredFusions: <WeaponPairKey>{},
          equippedWeapons: <WeaponId>{WeaponId.hyperRailgun},
          dailyChallengeDateKey: '2026-11-29',
        ),
      );
      expect(controller.profile.analytics.recentRuns, hasLength(1));

      await controller.exitGodMode();
      expect(controller.profile.analytics.recentRuns, isEmpty);
      expect(controller.profile.analytics.completedDailyDates, isEmpty);
    });
  });
}
