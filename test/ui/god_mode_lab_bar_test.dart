import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('hides Combo Lab strip and [LAB*] badge in normal mode', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(450, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      AegisHiveApp(
        gameFactory: () =>
            AegisHiveGame(autoStartWaves: false, isGodModeSession: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(tester.takeException(), isNull);
    expect(find.text('[LAB*]'), findsNothing);
    expect(find.byKey(const Key('lab_btn_fusion')), findsNothing);
    expect(find.byKey(const Key('lab_btn_mutate')), findsNothing);
    expect(find.byKey(const Key('lab_btn_god_shield')), findsNothing);
  });

  testWidgets(
    'GodModeLabBar drives live fusions, mutations, shield & infinite rerolls in God Mode',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(450, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late AegisHiveGame godGame;
      await tester.pumpWidget(
        AegisHiveApp(
          gameFactory: () => godGame = AegisHiveGame(
            autoStartWaves: false,
            isGodModeSession: true,
            runModifiers: const RunModifiers(
              domeMaxHp: 350.0,
              domeMaxShield: 150.0,
              shieldRegenPerSecond: 26.0,
              baseGuardianDamageMultiplier: 2.2,
              startingRerolls: 6,
              infiniteRerolls: true,
              hasTurretStartChip: false,
              hasBossKillHealChip: false,
              reactionDamageMultiplier: 1.0,
              scrapEarnedMultiplier: 1.0,
              ultimateChargeRateMultiplier: 1.0,
              counterWeaknessBonusMultiplier: 1.0,
              unlockedWeapons: null,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(tester.takeException(), isNull);
      expect(find.text('[LAB*]'), findsOneWidget);
      expect(find.byKey(const Key('lab_btn_fusion')), findsOneWidget);
      expect(find.byKey(const Key('lab_btn_mutate')), findsOneWidget);
      expect(find.byKey(const Key('lab_btn_god_shield')), findsOneWidget);
      expect(find.text('GOD-SHIELD: OFF'), findsOneWidget);

      // Toggle God-Shield ON and verify dome takes zero damage.
      await tester.tap(find.byKey(const Key('lab_btn_god_shield')));
      await tester.pump();
      expect(find.text('GOD-SHIELD: ON'), findsOneWidget);
      expect(godGame.runState.godShieldEnabled, isTrue);

      final hpBefore = godGame.runState.domeHp;
      final shieldBefore = godGame.runState.domeShield;
      godGame.applyDirectDomeDamage(500.0);
      expect(godGame.runState.domeHp, equals(hpBefore));
      expect(godGame.runState.domeShield, equals(shieldBefore));

      // Trigger +FUSION picker, pick Tesla Coil & Gravity Vortex, and activate live.
      await tester.tap(find.byKey(const Key('lab_btn_fusion')));
      await tester.pump();

      final chipA = find.byKey(const Key('lab_fuse_a_teslaCoil'));
      await tester.ensureVisible(chipA);
      await tester.tap(chipA);
      await tester.pump();

      final chipB = find.byKey(const Key('lab_fuse_b_gravityVortex'));
      await tester.ensureVisible(chipB);
      await tester.tap(chipB);
      await tester.pump();

      await tester.tap(find.byKey(const Key('lab_confirm_fusion')));
      await tester.pump();

      expect(
        godGame.activeFusions,
        contains(WeaponPairKey(WeaponId.teslaCoil, WeaponId.gravityVortex)),
      );

      // Trigger +MUTATE drawer and toggle Carapace Armor & Void Blinkers live.
      await tester.tap(find.byKey(const Key('lab_btn_mutate')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final dmgChip = find.byKey(const Key('lab_dmg_carapaceArmor'));
      await tester.ensureVisible(dmgChip);
      await tester.tap(dmgChip);
      await tester.pump();

      final behChip = find.byKey(const Key('lab_beh_voidBlinkers'));
      await tester.ensureVisible(behChip);
      await tester.tap(behChip);
      await tester.pump();

      await tester.tap(find.text('DONE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        godGame.hiveEngine.activeDamageMutations,
        contains(DamageMutationId.carapaceArmor),
      );
      expect(
        godGame.hiveEngine.activeBehavioralMutation,
        equals(BehavioralMutationId.voidBlinkers),
      );

      // Collapse and re-expand the lab strip cleanly.
      await tester.tap(find.byKey(const Key('lab_btn_collapse')));
      await tester.pump();
      expect(find.byKey(const Key('lab_btn_fusion')), findsNothing);
      await tester.tap(find.byKey(const Key('lab_btn_collapse')));
      await tester.pump();
      expect(find.byKey(const Key('lab_btn_fusion')), findsOneWidget);

      // Verify CardDraftModal shows infinite rerolls (∞) and stays infinite after tapping.
      godGame.openDraftOffer();
      await tester.pump();
      expect(find.text('REROLL (∞)'), findsOneWidget);
      await tester.tap(find.text('REROLL (∞)'));
      await tester.pump();
      expect(find.text('REROLL (∞)'), findsOneWidget);
    },
  );
}
