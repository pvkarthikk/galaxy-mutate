import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/app.dart';
import 'package:galaxy_mutate/game/galaxy_mutate_game.dart';

void main() {
  testWidgets('renders GameWidget<GalaxyMutateGame>', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GalaxyMutateApp());
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(GameWidget<GalaxyMutateGame>), findsOneWidget);
  });
}
