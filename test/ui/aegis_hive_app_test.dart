import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';

void main() {
  testWidgets(
    'renders full Phase 5 HUD, mutation chips, speed, and draft modal',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(450, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late AegisHiveGame game;
      await tester.pumpWidget(
        AegisHiveApp(
          gameFactory: () => game = AegisHiveGame(autoStartWaves: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byType(GameWidget<AegisHiveGame>), findsOneWidget);
      expect(find.text('WAVE 1 / 15'), findsOneWidget);
      expect(find.text('1x'), findsOneWidget);
      expect(find.text('OVERDRIVE'), findsOneWidget);
      expect(find.text('EMP REPAIR'), findsOneWidget);
      expect(find.text('TARGET: NEAREST'), findsOneWidget);

      await tester.tap(find.text('1x'));
      await tester.pump();
      expect(find.text('2x'), findsOneWidget);

      await tester.tap(find.text('TARGET: NEAREST'));
      await tester.pump();
      expect(find.text('TARGET: BOSS'), findsOneWidget);

      // Apply a Hive Damage Mutation and verify tappable chip popup.
      game.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
      game.hiveScanNotifier.value = game.hiveEngine.scanState;
      await tester.pump();

      expect(find.text('Carapace Armor'), findsOneWidget);
      await tester.tap(find.text('Carapace Armor'));
      await tester.pump();

      expect(find.text('Weakness: Thermal (+35%)'), findsOneWidget);
      await tester.tap(find.text('CLOSE'));
      await tester.pump();

      // Open Card Draft Modal, verify Counter Slot & Reroll, then pick Slot 1.
      game.openDraftOffer();
      await tester.pump();

      expect(find.text('REROLL (2)'), findsOneWidget);
      expect(find.text('Weakness: Carapace Armor'), findsOneWidget);

      await tester.tap(find.text('REROLL (2)'));
      await tester.pump();
      expect(find.text('REROLL (1)'), findsOneWidget);

      await tester.tap(find.text('Weakness: Carapace Armor'));
      await tester.pump();
      expect(find.text('REROLL (1)'), findsNothing);
      expect(game.isSimulationPaused, isFalse);
    },
  );
}
