import 'package:flame/game.dart';
import 'package:flutter/painting.dart';

import 'galaxy_world.dart';

/// Main Flame game instance for Galaxy Mutate.
class GalaxyMutateGame extends FlameGame<GalaxyWorld> {
  /// Creates a [GalaxyMutateGame] backed by a [GalaxyWorld].
  GalaxyMutateGame() : super(world: GalaxyWorld());

  /// Deep-space background color used across the game viewport.
  static const Color spaceBackgroundColor = Color(0xFF060918);

  @override
  Color backgroundColor() => spaceBackgroundColor;
}
