import 'package:flame/components.dart';

import 'arena/fortress_dome_component.dart';
import 'components/space_grid_background_component.dart';
import 'entities/guardian_weapon_component.dart';
import 'vfx/screen_flash_component.dart';

/// Fixed-coordinate Flame world containing the Aegis Hive combat arena.
class AegisHiveWorld extends World {
  /// Procedural Fortress Dome arc, Shield/HP gauges, and 4 turret mounts.
  late final FortressDomeComponent dome;

  /// Central Guardian auto-targeting turret.
  late final GuardianWeaponComponent guardian;

  /// Full-arena decaying vignette & impact flash overlay.
  late final ScreenFlashComponent screenFlash;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    dome = FortressDomeComponent();
    guardian = GuardianWeaponComponent();
    screenFlash = ScreenFlashComponent();
    await addAll([SpaceGridBackgroundComponent(), dome, guardian, screenFlash]);
  }
}
