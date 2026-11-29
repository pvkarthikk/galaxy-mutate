import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/hive/hive_config.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';
import 'package:material_ui/material_ui.dart';

class _JsonStringSaveRepository implements SaveRepository {
  String? _encodedJson;

  @override
  bool get persistsToDisk => true;

  @override
  Future<PlayerProfile> loadProfile() async {
    if (_encodedJson == null) {
      return PlayerProfile.initial();
    }
    final raw = jsonDecode(_encodedJson!) as Map<String, Object?>;
    return PlayerProfile.fromJson(raw);
  }

  @override
  Future<void> saveProfile(PlayerProfile profile) async {
    _encodedJson = jsonEncode(profile.toJson());
  }

  @override
  Future<void> resetProfile() async {
    _encodedJson = jsonEncode(PlayerProfile.initial().toJson());
  }
}

void main() {
  Future<void> pumpTransition(WidgetTester tester) async {
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets(
    'navigates all 5 screens, persists Hive Config, pauses on lifecycle, and renders Debrief Breakdown',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(450, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final diskRepo = _JsonStringSaveRepository();
      await diskRepo.saveProfile(PlayerProfile.initial().copyWith(scrap: 150));

      final session = SessionController(diskRepository: diskRepo);
      await session.initialize();

      late AegisHiveGame combatGame;
      await tester.pumpWidget(
        AegisHiveApp(
          sessionController: session,
          gameFactory: () => combatGame = AegisHiveGame(
            stageNumber: session.profile.selectedStage,
            hiveConfig: session.profile.hiveConfig,
            runModifiers: session.currentRunModifiers,
            initialDiscoveredFusions: session.profile.discoveredFusions,
            isGodModeSession: session.isGodMode,
            showFloatingCallouts: session.profile.showFloatingCallouts,
            autoStartWaves: false,
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('AEGIS HIVE'), findsOneWidget);
      expect(find.byKey(const Key('hub_deploy_btn')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Session-only — progress not saved'),
        200.0,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Session-only — progress not saved'), findsOneWidget);

      // 1. Open Upgrades & Chips drawer and purchase Dome Armor Plating (60 Scrap).
      final upgradesBtn = find.byKey(const Key('hub_upgrades_btn'));
      await tester.scrollUntilVisible(
        upgradesBtn,
        -200.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(upgradesBtn);
      await tester.pumpAndSettle();
      await tester.tap(upgradesBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upgrade_buy_domeMaxHp')));
      await tester.pumpAndSettle();
      expect(
        session.profile.upgradeLevel(PermanentUpgradeId.domeMaxHp),
        equals(1),
      );
      expect(session.profile.scrap, equals(90));

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // 2. Navigate Command Hub -> Screen 2 (Hive Config), switch to Ruthless & persist.
      await tester.tap(find.byKey(const Key('hub_hive_config_btn')));
      await tester.pumpAndSettle();

      expect(find.text('EVOLUTION PRESETS'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hive_preset_ruthless')));
      await tester.pump();

      final reloadedSession = SessionController(diskRepository: diskRepo);
      await reloadedSession.initialize();
      expect(
        reloadedSession.profile.hiveConfig.preset,
        equals(HiveDifficultyPreset.ruthless),
      );

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Preset: RUTHLESS • 2W cadence'), findsOneWidget);

      // 3. Navigate Command Hub -> Screen 3 (Combo Codex) and return.
      await tester.tap(find.byKey(const Key('hub_codex_btn')));
      await tester.pumpAndSettle();
      expect(find.text('10×10 TRIGGER × PAYLOAD MATRIX'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // 4. Navigate Command Hub -> Screen 4 (Combat Arena).
      final deployBtn = find.byKey(const Key('hub_deploy_btn'));
      await tester.scrollUntilVisible(
        deployBtn,
        -200.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(deployBtn);
      await tester.pumpAndSettle();
      await tester.tap(deployBtn);
      await pumpTransition(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('WAVE 1 / 15'), findsOneWidget);

      // Simulate AppLifecycleState.paused auto-pausing active combat, then foregrounding.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(combatGame.runState.isPaused, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('PAUSED'), findsOneWidget);

      // Resume, deal some thermal damage with an active mutation, then breach dome.
      await tester.tap(find.text('RESUME'));
      await tester.pump();
      combatGame.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
      final target = combatGame.spawnEnemy(
        archetype: EnemyArchetype.swarmer,
        x: 225.0,
        y: 220.0,
      );
      combatGame.update(0.016);
      target.applyHit(
        DamageRequest(
          targetEnemyId: target.enemyId,
          baseDamage: 20.0,
          element: ElementType.thermal,
          sourceWeaponId: WeaponId.flamewheel,
          targetX: target.position.x,
          targetY: target.position.y,
        ),
      );
      combatGame.applyDirectDomeDamage(600.0);
      expect(combatGame.latestRunOutcome.value, isNotNull);

      // Allow PostRunDebriefScreen (Screen 5) navigation to complete.
      await pumpTransition(tester);

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('debrief_damage_chart')), findsOneWidget);
      expect(find.text('DAMAGE & MUTATION BREAKDOWN'), findsOneWidget);
      expect(find.text('Thermal'), findsOneWidget);
      expect(find.textContaining('Carapace Armor'), findsOneWidget);
      expect(
        find.byKey(const Key('debrief_upgrade_and_retry')),
        findsOneWidget,
      );

      // Return cleanly back to Command Hub.
      final hubBtn = find.byKey(const Key('debrief_hub'));
      await tester.ensureVisible(hubBtn);
      await tester.tap(hubBtn);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('AEGIS HIVE'),
        -200.0,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('AEGIS HIVE'), findsOneWidget);
    },
  );
}
