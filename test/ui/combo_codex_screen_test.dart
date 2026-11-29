import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_matrix.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/ui/combo_codex_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'renders 10x10 Combo Codex cleanly at 450x800 and opens cell details',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(450, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final discovered = WeaponPairKey(
        WeaponId.aeroShotgun,
        WeaponId.flamewheel,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ComboCodexScreen(
            discoveredFusions: <WeaponPairKey>{discovered},
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('COMBO CODEX'), findsOneWidget);
      expect(find.text('1 / 45'), findsOneWidget);
      expect(find.text('1 / 45 UNLOCKED'), findsOneWidget);

      // Tap discovered pair cell and verify Trigger × Payload modal details.
      await tester.tap(
        find.byKey(const Key('codex_cell_aeroShotgun_flamewheel')),
      );
      await tester.pump();

      final expectedPair = FusionCatalog.pairFor(
        WeaponId.aeroShotgun,
        WeaponId.flamewheel,
      );
      expect(find.text(expectedPair.pairName), findsOneWidget);
      expect(find.text(expectedPair.forward.description), findsOneWidget);

      await tester.tap(find.text('CLOSE'));
      await tester.pump();

      // Tap undiscovered pair cell and verify locked hint dialog.
      await tester.tap(find.byKey(const Key('codex_cell_teslaCoil_hivePod')));
      await tester.pump();

      expect(find.text('Tesla Coil × Hive Pod'), findsOneWidget);
      expect(find.textContaining('Locked Pair.'), findsOneWidget);
    },
  );
}
