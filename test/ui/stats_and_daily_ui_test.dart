import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/progression/daily_challenge.dart';
import 'package:galaxy_mutate/domain/progression/offline_stats.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/progression/run_outcome.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';
import 'package:galaxy_mutate/ui/stats_dashboard_screen.dart';
import 'package:material_ui/material_ui.dart';

class _InMemoryStatsSaveRepo implements SaveRepository {
  _InMemoryStatsSaveRepo(PlayerProfile initial)
    : _raw = jsonEncode(initial.toJson());

  String _raw;

  @override
  bool get persistsToDisk => true;

  @override
  Future<PlayerProfile> loadProfile() async {
    return PlayerProfile.fromJson(jsonDecode(_raw) as Map<String, Object?>);
  }

  @override
  Future<void> saveProfile(PlayerProfile profile) async {
    _raw = jsonEncode(profile.toJson());
  }

  @override
  Future<void> resetProfile() async {
    _raw = jsonEncode(PlayerProfile.initial().toJson());
  }
}

void main() {
  group('Stats Dashboard & Daily Challenge UI Integration', () {
    testWidgets(
      'navigates Hub -> StatsDashboardScreen with populated history and zero overflows on 360x640 at 1.3x scale',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final seededProfile = PlayerProfile.initial()
            .copyWith(scrap: 180, totalRunsPlayed: 2, totalVictories: 1)
            .applyRunOutcome(
              const RunOutcomeSummary(
                stageNumber: 1,
                isVictory: true,
                waveReached: 15,
                enemiesDefeated: 132,
                runScrapEarned: 95,
                clearBonusScrap: 60,
                runBlueprintsEarned: 1,
                clearBonusBlueprints: 2,
                allRunDiscoveredFusions: <WeaponPairKey>{},
                newlyDiscoveredFusions: <WeaponPairKey>{},
                runDurationSeconds: 112.0,
                reactionTriggers: 24,
                fusionActivations: 14,
                damageMitigatedByMutations: 180.0,
                weaknessBonusDamage: 260.0,
                equippedWeapons: <WeaponId>{
                  WeaponId.aeroShotgun,
                  WeaponId.flamewheel,
                },
                dailyChallengeDateKey: '2026-11-29',
              ),
            );

        final session = SessionController(
          diskRepository: _InMemoryStatsSaveRepo(seededProfile),
        );
        await session.initialize();

        await tester.pumpWidget(AegisHiveApp(sessionController: session));
        await tester.pump();

        expect(tester.takeException(), isNull);
        final statsBtn = find.byKey(const Key('hub_stats_btn'));
        await tester.scrollUntilVisible(
          statsBtn,
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(statsBtn);
        await tester.pumpAndSettle();

        expect(find.byType(StatsDashboardScreen), findsOneWidget);
        expect(find.byKey(const Key('stats_dashboard_list')), findsOneWidget);
        expect(find.text('COMMAND STATS & HISTORY'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Aero-Shotgun'),
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Aero-Shotgun'), findsOneWidget);
        expect(find.text('Flamewheel'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('DAILY 2026-11-29'),
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('DAILY 2026-11-29'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'launches Daily Seeded Challenge into CombatScreen with curated seed, loadout, and zero overflows',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(450, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final today = DailyChallengeCatalog.forDate(DateTime.now());
        final session = SessionController(
          diskRepository: _InMemoryStatsSaveRepo(
            PlayerProfile(
              scrap: 0,
              blueprints: 0,
              highestStageUnlocked: 1,
              clearedStages: const <int>{},
              selectedStage: 1,
              upgradeLevels: const {},
              unlockedChips: const {},
              equippedChips: const [],
              unlockedWeapons: const {
                WeaponId.aeroShotgun,
                WeaponId.flamewheel,
              },
              discoveredFusions: const {},
              hiveConfig: today.hiveConfig,
              analytics: OfflineAnalyticsStats.empty(),
            ),
          ),
        );
        await session.initialize();

        await tester.pumpWidget(AegisHiveApp(sessionController: session));
        await tester.pump();

        final dailyBtn = find.byKey(const Key('hub_daily_challenge_btn'));
        await tester.scrollUntilVisible(
          dailyBtn,
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(dailyBtn);
        await tester.pumpAndSettle();
        await tester.tap(dailyBtn);

        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        expect(find.byKey(const Key('combat_arena_viewport')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
