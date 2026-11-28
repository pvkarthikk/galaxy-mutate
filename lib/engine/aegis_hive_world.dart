import 'package:flame/components.dart';

import 'components/space_grid_background_component.dart';

/// Fixed-coordinate Flame world containing the Aegis Hive combat arena.
class AegisHiveWorld extends World {
  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await add(SpaceGridBackgroundComponent());
  }
}
