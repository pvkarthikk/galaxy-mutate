import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final viewportSize in const <Size>[Size(450, 800), Size(412, 915)]) {
    testWidgets(
      'keeps top HUD, battlefield viewport, and bottom dock strictly non-overlapping at ${viewportSize.width.toInt()}x${viewportSize.height.toInt()}',
      (WidgetTester tester) async {
        tester.view.physicalSize = viewportSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late AegisHiveGame game;
        await tester.pumpWidget(
          AegisHiveApp(
            gameFactory: () => game = AegisHiveGame(
              autoStartWaves: false,
              initialLoadout: const <int, ({WeaponId weaponId, int level})>{
                0: (weaponId: WeaponId.stormSpire, level: 2),
                1: (weaponId: WeaponId.focusBeam, level: 2),
                2: (weaponId: WeaponId.flamewheel, level: 2),
                3: (weaponId: WeaponId.hivePod, level: 2),
              },
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));

        // Activate maximum mutation badges (2 Damage + 1 Behavioral).
        game.hiveEngine.applyDamageMutation(DamageMutationId.refractiveAura);
        game.hiveEngine.applyDamageMutation(DamageMutationId.groundedShell);
        game.hiveEngine.setBehavioralMutation(
          BehavioralMutationId.voidBlinkers,
        );
        game.hiveScanNotifier.value = game.hiveEngine.scanState;
        await tester.pump(const Duration(milliseconds: 16));

        expect(tester.takeException(), isNull);
        expect(find.text('OVERDRIVE'), findsOneWidget);
        expect(find.text('EMP REPAIR'), findsOneWidget);
        expect(find.text('TARGET: NEAREST'), findsOneWidget);

        final topHudRect = tester.getRect(
          find.byKey(const Key('combat_top_hud')),
        );
        final viewportRect = tester.getRect(
          find.byKey(const Key('combat_arena_viewport')),
        );
        final bottomDockRect = tester.getRect(
          find.byKey(const Key('combat_bottom_dock')),
        );
        final gameRect = tester.getRect(find.byType(GameWidget<AegisHiveGame>));

        expect(topHudRect.bottom, lessThanOrEqualTo(viewportRect.top + 1.5));
        expect(
          viewportRect.bottom,
          lessThanOrEqualTo(bottomDockRect.top + 1.5),
        );
        expect(gameRect.top, greaterThanOrEqualTo(topHudRect.bottom - 1.5));
        expect(gameRect.bottom, lessThanOrEqualTo(bottomDockRect.top + 1.5));
        expect(gameRect.height, greaterThanOrEqualTo(450.0));
      },
    );
  }

  testWidgets(
    'keeps expanded GodModeLabBar above battlefield viewport without overlap at 450x800',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(450, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late AegisHiveGame game;
      await tester.pumpWidget(
        AegisHiveApp(
          gameFactory: () => game = AegisHiveGame(
            autoStartWaves: false,
            isGodModeSession: true,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      game.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
      game.hiveScanNotifier.value = game.hiveEngine.scanState;
      await tester.pump(const Duration(milliseconds: 16));

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('lab_btn_fusion')), findsOneWidget);

      final topHudRect = tester.getRect(
        find.byKey(const Key('combat_top_hud')),
      );
      final viewportRect = tester.getRect(
        find.byKey(const Key('combat_arena_viewport')),
      );
      final bottomDockRect = tester.getRect(
        find.byKey(const Key('combat_bottom_dock')),
      );
      final gameRect = tester.getRect(find.byType(GameWidget<AegisHiveGame>));

      expect(topHudRect.bottom, lessThanOrEqualTo(viewportRect.top + 1.5));
      expect(viewportRect.bottom, lessThanOrEqualTo(bottomDockRect.top + 1.5));
      expect(gameRect.top, greaterThanOrEqualTo(topHudRect.bottom - 1.5));
      expect(gameRect.height, greaterThanOrEqualTo(420.0));
    },
  );
}
