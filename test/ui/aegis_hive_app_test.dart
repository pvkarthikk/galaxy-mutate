import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';

void main() {
  testWidgets('boots AegisHiveApp with GameWidget<AegisHiveGame>', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const AegisHiveApp());
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(GameWidget<AegisHiveGame>), findsOneWidget);
  });
}
