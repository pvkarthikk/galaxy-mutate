import 'dart:ui';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/engine/arena/fortress_dome_component.dart';
import 'package:galaxy_mutate/engine/components/space_grid_background_component.dart';
import 'package:galaxy_mutate/engine/entities/guardian_weapon_component.dart';

void main() {
  group('AegisHiveGame', () {
    testWithGame<AegisHiveGame>(
      'uses deep-space background color',
      AegisHiveGame.new,
      (game) async {
        expect(
          game.backgroundColor(),
          equals(AegisHiveGame.spaceBackgroundColor),
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'configures 450x800 fixed resolution camera anchored at topLeft',
      AegisHiveGame.new,
      (game) async {
        await game.ready();

        final viewport = game.camera.viewport;
        expect(viewport, isA<FixedResolutionViewport>());
        expect(
          (viewport as FixedResolutionViewport).resolution,
          equals(Vector2(450, 800)),
        );
        expect(viewport.virtualSize, equals(Vector2(450, 800)));
        expect(game.camera.viewfinder.anchor, equals(Anchor.topLeft));
        expect(
          game.camera.visibleWorldRect,
          equals(const Rect.fromLTWH(0, 0, 450, 800)),
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'mounts background, FortressDome with 4 turret slots, and Guardian',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        await game.ready();

        final backgrounds = game.world.children
            .whereType<SpaceGridBackgroundComponent>()
            .toList();
        expect(backgrounds, hasLength(1));
        expect(backgrounds.single.size, equals(Vector2(450, 800)));

        final domes = game.world.children
            .whereType<FortressDomeComponent>()
            .toList();
        expect(domes, hasLength(1));
        expect(domes.single.turretMountPositions, hasLength(4));

        final guardians = game.world.children
            .whereType<GuardianWeaponComponent>()
            .toList();
        expect(guardians, hasLength(1));
      },
    );
  });
}
