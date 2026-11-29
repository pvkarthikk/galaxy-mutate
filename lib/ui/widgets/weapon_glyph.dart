import 'package:material_ui/material_ui.dart';

import '../../domain/weapons/weapon_id.dart';
import '../../engine/vfx/weapon_art_renderer.dart';

/// Flutter widget rendering the procedural mechanical turret icon for
/// [weaponId] across HUD slots, pickers, and upgrade draft cards.
class WeaponGlyph extends StatelessWidget {
  /// Creates a [WeaponGlyph] sized to [size] logical pixels.
  const WeaponGlyph({
    super.key,
    required this.weaponId,
    required this.accentColor,
    this.size = 24.0,
    this.isJammed = false,
  });

  /// Weapon silhouette to draw.
  final WeaponId weaponId;

  /// Elemental accent tint.
  final Color accentColor;

  /// Square bounding size of the glyph.
  final double size;

  /// Optional EMP-jammed visual state.
  final bool isJammed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _WeaponGlyphPainter(
          weaponId: weaponId,
          accentColor: accentColor,
          isJammed: isJammed,
        ),
      ),
    );
  }
}

class _WeaponGlyphPainter extends CustomPainter {
  const _WeaponGlyphPainter({
    required this.weaponId,
    required this.accentColor,
    required this.isJammed,
  });

  final WeaponId weaponId;
  final Color accentColor;
  final bool isJammed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height * 0.56);
    WeaponArtRenderer.drawTurretWeapon(
      canvas,
      weaponId: weaponId,
      accentColor: accentColor,
      radius: size.shortestSide * 0.36,
      isJammed: isJammed,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WeaponGlyphPainter oldDelegate) {
    return oldDelegate.weaponId != weaponId ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isJammed != isJammed;
  }
}
