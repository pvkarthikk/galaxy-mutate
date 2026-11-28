import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/game/components/galaxy_core_component.dart';
import 'package:galaxy_mutate/game/galaxy_mutate_game.dart';

void main() {
  group('GalaxyMutateGame', () {
    testWithGame<GalaxyMutateGame>(
      'uses deep-space background color',
      GalaxyMutateGame.new,
      (game) async {
        expect(
          game.backgroundColor(),
          equals(GalaxyMutateGame.spaceBackgroundColor),
        );
      },
    );

    testWithGame<GalaxyMutateGame>(
      'loads GalaxyWorld with core component and title',
      GalaxyMutateGame.new,
      (game) async {
        await game.ready();

        final cores = game.world.children.whereType<GalaxyCoreComponent>();
        expect(cores, hasLength(1));
        expect(game.world.title.text, equals('GALAXY MUTATE'));
      },
    );

    testWithGame<GalaxyMutateGame>(
      'updates core rotation when game ticks',
      GalaxyMutateGame.new,
      (game) async {
        await game.ready();

        game.update(0.5);

        expect(game.world.core.angle, closeTo(0.375, 1e-6));
      },
    );
  });
}
