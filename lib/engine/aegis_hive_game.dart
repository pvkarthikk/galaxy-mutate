import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import '../domain/arena_constants.dart';
import 'aegis_hive_world.dart';

/// Root Flame game for Aegis Hive running on a fixed 450x800 portrait arena.
class AegisHiveGame extends FlameGame<AegisHiveWorld> {
  /// Creates an [AegisHiveGame] with fixed 9:16 logical camera resolution.
  AegisHiveGame()
    : super(
        world: AegisHiveWorld(),
        camera: CameraComponent.withFixedResolution(
          width: ArenaConstants.worldWidth,
          height: ArenaConstants.worldHeight,
        ),
      );

  /// Base deep-space background color used behind the viewport and scaffold.
  static const Color spaceBackgroundColor = Color(0xFF050814);

  @override
  Color backgroundColor() => spaceBackgroundColor;

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    await super.onLoad();
  }
}
