import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';

void main() {
  testWidgets('renders Phase 1-3 combat HUD, turret slots, and cycles target', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      AegisHiveApp(gameFactory: () => AegisHiveGame(autoStartWaves: false)),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(GameWidget<AegisHiveGame>), findsOneWidget);
    expect(find.text('WAVE 1 / 15'), findsOneWidget);
    expect(find.text('TARGET: NEAREST'), findsOneWidget);
    expect(find.text('T1'), findsOneWidget);
    expect(find.text('T4'), findsOneWidget);

    await tester.tap(find.text('TARGET: NEAREST'));
    await tester.pump();

    expect(find.text('TARGET: BOSS'), findsOneWidget);

    await tester.tap(find.text('T1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('TURRET SLOT T1'), findsOneWidget);
    expect(find.text('Flamewheel'), findsOneWidget);
  });
}
