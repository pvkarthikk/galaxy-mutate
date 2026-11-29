import 'dart:math' as math;
import 'dart:ui';

import '../../domain/weapons/weapon_id.dart';

/// Shared 100% procedural Canvas art renderer for all 10 turret weapons.
///
/// Uses cached static [Paint] instances so rendering turrets, HUD slots,
/// pickers, and draft glyphs incurs zero per-frame [Paint] allocations.
abstract final class WeaponArtRenderer {
  static final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  static final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;

  /// Renders weapon [weaponId] centered at `(0, 0)` facing straight up (`-Y`).
  static void drawTurretWeapon(
    Canvas canvas, {
    required WeaponId weaponId,
    required Color accentColor,
    required double radius,
    double timeSeconds = 0.0,
    double recoilOffset = 0.0,
    double muzzleFlash = 0.0,
    bool isJammed = false,
  }) {
    final effectiveAccent = isJammed ? const Color(0xFF64748B) : accentColor;
    final darkHull = isJammed
        ? const Color(0xFF1E293B)
        : const Color(0xFF0B162C);
    final midSteel = isJammed
        ? const Color(0xFF475569)
        : const Color(0xFF284673);
    final lightSteel = isJammed
        ? const Color(0xFF64748B)
        : const Color(0xFF94B8E8);

    // Armored octagonal turret pedestal.
    final baseOct = _regularOctagon(Offset.zero, radius * 0.86);
    canvas.drawPath(baseOct, _fillPaint..color = darkHull);
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, radius * 0.10)
      ..color = midSteel;
    canvas.drawPath(baseOct, _strokePaint);

    _strokePaint
      ..strokeWidth = math.max(0.9, radius * 0.08)
      ..color = effectiveAccent.withValues(alpha: 0.22);
    canvas.drawCircle(Offset.zero, radius * 0.62, _strokePaint);

    // Recoil-animated upper weapon carriage.
    canvas.save();
    canvas.translate(0.0, recoilOffset);

    switch (weaponId) {
      case WeaponId.aeroShotgun:
        _drawAeroShotgun(canvas, radius, effectiveAccent, darkHull, lightSteel);
      case WeaponId.hyperRailgun:
        _drawHyperRailgun(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          timeSeconds,
        );
      case WeaponId.flamewheel:
        _drawFlamewheel(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          timeSeconds,
          isJammed,
        );
      case WeaponId.skyBarrage:
        _drawSkyBarrage(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          isJammed,
        );
      case WeaponId.teslaCoil:
        _drawTeslaCoil(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          timeSeconds,
          isJammed,
        );
      case WeaponId.stormSpire:
        _drawStormSpire(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          timeSeconds,
          isJammed,
        );
      case WeaponId.prismLaser:
        _drawPrismLaser(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          timeSeconds,
        );
      case WeaponId.focusBeam:
        _drawFocusBeam(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          timeSeconds,
        );
      case WeaponId.hivePod:
        _drawHivePod(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          timeSeconds,
          isJammed,
        );
      case WeaponId.gravityVortex:
        _drawGravityVortex(
          canvas,
          radius,
          effectiveAccent,
          darkHull,
          lightSteel,
          timeSeconds,
          isJammed,
        );
    }

    if (muzzleFlash > 0.01 && !isJammed) {
      _drawMuzzleFlash(canvas, radius, effectiveAccent, muzzleFlash);
    }

    canvas.restore();

    if (isJammed) {
      _drawJamStatic(canvas, radius, timeSeconds);
    }
  }

  static void _drawAeroShotgun(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, r * 0.09);

    // Side rotary drum magazine.
    canvas.drawCircle(
      Offset(-r * 0.44, r * 0.14),
      r * 0.28,
      _fillPaint..color = darkHull,
    );
    canvas.drawCircle(
      Offset(-r * 0.44, r * 0.14),
      r * 0.28,
      _strokePaint..color = accent,
    );

    // Wide flared twin-choke barrel shroud.
    final shroud = Path()
      ..moveTo(-r * 0.36, r * 0.42)
      ..lineTo(-r * 0.56, -r * 0.96)
      ..lineTo(r * 0.56, -r * 0.96)
      ..lineTo(r * 0.36, r * 0.42)
      ..close();
    canvas.drawPath(shroud, _fillPaint..color = const Color(0xFF14274A));
    canvas.drawPath(shroud, _strokePaint..color = steel);

    // Twin bore barrels & muzzle chokes.
    for (final side in const <double>[-1.0, 1.0]) {
      final bx = side * r * 0.24;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(bx, -r * 0.48),
            width: r * 0.28,
            height: r * 1.18,
          ),
          Radius.circular(r * 0.06),
        ),
        _fillPaint..color = steel,
      );
      canvas.drawCircle(
        Offset(bx, -r * 1.04),
        r * 0.13,
        _fillPaint..color = accent.withValues(alpha: 0.95),
      );
    }

    // Receiver cooling slats.
    for (var i = 0; i < 3; i++) {
      final y = -r * 0.18 + i * r * 0.20;
      canvas.drawLine(
        Offset(-r * 0.24, y),
        Offset(r * 0.24, y),
        _strokePaint..color = accent.withValues(alpha: 0.75),
      );
    }
  }

  static void _drawHyperRailgun(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    double t,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(0.9, r * 0.08);

    // Rear power breech block.
    final breechRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, r * 0.26),
        width: r * 0.90,
        height: r * 0.62,
      ),
      Radius.circular(r * 0.12),
    );
    canvas.drawRRect(breechRect, _fillPaint..color = darkHull);
    canvas.drawRRect(breechRect, _strokePaint..color = accent);

    // Glowing plasma channel core between the rails.
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(0, -r * 0.56),
        width: r * 0.16,
        height: r * 1.48,
      ),
      _fillPaint..color = accent.withValues(alpha: 0.45),
    );
    _strokePaint
      ..color = const Color(0xFFE0F2FE)
      ..strokeWidth = math.max(1.0, r * 0.10)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, r * 0.12), Offset(0, -r * 1.32), _strokePaint);

    // Long parallel magnetic accelerator rails.
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeWidth = math.max(0.9, r * 0.08);
    for (final side in const <double>[-1.0, 1.0]) {
      final rail = Path()
        ..moveTo(side * r * 0.16, r * 0.20)
        ..lineTo(side * r * 0.34, r * 0.20)
        ..lineTo(side * r * 0.25, -r * 1.40)
        ..lineTo(side * r * 0.12, -r * 1.34)
        ..close();
      canvas.drawPath(rail, _fillPaint..color = steel);
      canvas.drawPath(
        rail,
        _strokePaint..color = accent.withValues(alpha: 0.85),
      );
    }

    // 3 Sequentially pulsing magnetic capacitor coils.
    _strokePaint
      ..strokeWidth = math.max(1.2, r * 0.11)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final y = -r * 0.22 - i * r * 0.38;
      final pulse = 0.45 + 0.55 * math.max(0.0, math.sin(t * 6.0 - i * 1.1));
      canvas.drawLine(
        Offset(-r * 0.34, y),
        Offset(r * 0.34, y),
        _strokePaint..color = accent.withValues(alpha: pulse),
      );
    }
  }

  static void _drawFlamewheel(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    double t,
    bool isJammed,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, r * 0.09);

    // Rear thermal forge vent.
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(0, r * 0.25),
        width: r * 0.86,
        height: r * 0.64,
      ),
      0.2,
      math.pi - 0.4,
      true,
      _fillPaint..color = accent.withValues(alpha: 0.55),
    );

    // Curved saw-launcher cradle arms.
    for (final side in const <double>[-1.0, 1.0]) {
      final arm = Path()
        ..moveTo(side * r * 0.24, r * 0.32)
        ..lineTo(side * r * 0.66, -r * 0.18)
        ..lineTo(side * r * 0.52, -r * 0.92)
        ..lineTo(side * r * 0.34, -r * 0.72)
        ..lineTo(side * r * 0.40, -r * 0.14)
        ..lineTo(side * r * 0.16, r * 0.18)
        ..close();
      canvas.drawPath(arm, _fillPaint..color = darkHull);
      canvas.drawPath(arm, _strokePaint..color = steel);
    }

    // Spinning loaded fiery sawblade in cradle.
    canvas.save();
    canvas.translate(0, -r * 0.42);
    if (!isJammed) {
      canvas.rotate(t * 7.0);
    }
    final bladeRadius = r * 0.44;
    final sawPath = _sawbladePath(Offset.zero, bladeRadius, 8);
    canvas.drawPath(sawPath, _fillPaint..color = const Color(0xFFFFB703));
    canvas.drawPath(sawPath, _strokePaint..color = accent);
    canvas.drawCircle(
      Offset.zero,
      bladeRadius * 0.42,
      _fillPaint..color = const Color(0xFF1F2937),
    );
    canvas.drawCircle(
      Offset.zero,
      bladeRadius * 0.18,
      _fillPaint..color = const Color(0xFFFFF3B0),
    );
    canvas.restore();
  }

  static void _drawSkyBarrage(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    bool isJammed,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, r * 0.09);

    // Swept missile stabilizer side fins.
    final fins = Path()
      ..moveTo(-r * 0.76, r * 0.28)
      ..lineTo(-r * 0.48, -r * 0.34)
      ..lineTo(r * 0.48, -r * 0.34)
      ..lineTo(r * 0.76, r * 0.28)
      ..close();
    canvas.drawPath(fins, _fillPaint..color = const Color(0xFF1A2942));
    canvas.drawPath(fins, _strokePaint..color = steel);

    // Angled armored quad-cell pod block.
    final podRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, -r * 0.28),
        width: r * 1.18,
        height: r * 1.10,
      ),
      Radius.circular(r * 0.18),
    );
    canvas.drawRRect(podRect, _fillPaint..color = darkHull);
    canvas.drawRRect(podRect, _strokePaint..color = accent);

    // 2x2 recessed launch tubes + visible red-orange warhead noses.
    final offsets = <Offset>[
      Offset(-r * 0.26, -r * 0.56),
      Offset(r * 0.26, -r * 0.56),
      Offset(-r * 0.26, -r * 0.04),
      Offset(r * 0.26, -r * 0.04),
    ];
    for (final cell in offsets) {
      canvas.drawCircle(
        cell,
        r * 0.20,
        _fillPaint..color = const Color(0xFF040812),
      );
      canvas.drawCircle(
        cell,
        r * 0.13,
        _fillPaint..color = isJammed ? steel : accent,
      );
      canvas.drawCircle(
        Offset(cell.dx, cell.dy - r * 0.03),
        r * 0.06,
        _fillPaint..color = const Color(0xFFFFE58F),
      );
    }
  }

  static void _drawTeslaCoil(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    double t,
    bool isJammed,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, r * 0.09);

    // Stepped copper-blue transformer base.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, r * 0.26),
          width: r * 0.92,
          height: r * 0.42,
        ),
        Radius.circular(r * 0.12),
      ),
      _fillPaint..color = const Color(0xFF43291F),
    );

    // Central conductive pylon spire.
    final spire = Path()
      ..moveTo(-r * 0.26, r * 0.22)
      ..lineTo(-r * 0.10, -r * 0.88)
      ..lineTo(r * 0.10, -r * 0.88)
      ..lineTo(r * 0.26, r * 0.22)
      ..close();
    canvas.drawPath(spire, _fillPaint..color = darkHull);
    canvas.drawPath(spire, _strokePaint..color = steel);

    // Twin elliptical induction rings.
    _strokePaint
      ..color = accent
      ..strokeWidth = math.max(1.2, r * 0.11);
    for (final ringY in <double>[-r * 0.22, -r * 0.56]) {
      final w = ringY < -r * 0.4 ? r * 0.92 : r * 1.18;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(0, ringY), width: w, height: r * 0.30),
        _strokePaint,
      );
    }

    // High-voltage discharge crown sphere.
    final crown = Offset(0, -r * 0.96);
    canvas.drawCircle(
      crown,
      r * 0.28,
      _fillPaint..color = accent.withValues(alpha: 0.38),
    );
    canvas.drawCircle(
      crown,
      r * 0.18,
      _fillPaint..color = const Color(0xFFE0F7FF),
    );

    // Tiny animated spark whisker.
    if (!isJammed) {
      final dir = (math.sin(t * 15.0) >= 0) ? 1.0 : -1.0;
      final arc = Path()
        ..moveTo(crown.dx, crown.dy)
        ..lineTo(crown.dx + dir * r * 0.36, crown.dy - r * 0.18)
        ..lineTo(crown.dx + dir * r * 0.20, crown.dy - r * 0.34)
        ..lineTo(crown.dx + dir * r * 0.48, crown.dy - r * 0.40);
      _strokePaint
        ..color = const Color(0xFFBAE6FD)
        ..strokeWidth = math.max(0.9, r * 0.08);
      canvas.drawPath(arc, _strokePaint);
    }
  }

  static void _drawStormSpire(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    double t,
    bool isJammed,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, r * 0.09);

    // Tall central weather-rod obelisk.
    final obelisk = Path()
      ..moveTo(0, -r * 1.28)
      ..lineTo(r * 0.24, r * 0.36)
      ..lineTo(-r * 0.24, r * 0.36)
      ..close();
    canvas.drawPath(obelisk, _fillPaint..color = darkHull);
    canvas.drawPath(obelisk, _strokePaint..color = accent);

    // Angled side lightning attractor prongs.
    _strokePaint
      ..color = steel
      ..strokeWidth = math.max(1.2, r * 0.11)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final side in const <double>[-1.0, 1.0]) {
      final prong = Path()
        ..moveTo(side * r * 0.20, 0)
        ..lineTo(side * r * 0.68, -r * 0.48)
        ..lineTo(side * r * 0.56, -r * 0.96);
      canvas.drawPath(prong, _strokePaint);
      canvas.drawCircle(
        Offset(side * r * 0.56, -r * 0.96),
        r * 0.10,
        _fillPaint..color = accent,
      );
    }

    // Orbiting electrostatic nodes.
    final orbitAngle = isJammed ? 0.4 : t * 3.5;
    for (var i = 0; i < 2; i++) {
      final theta = orbitAngle + i * math.pi;
      final nx = math.cos(theta) * r * 0.52;
      final ny = -r * 0.58 + math.sin(theta) * r * 0.16;
      canvas.drawCircle(
        Offset(nx, ny),
        r * 0.09,
        _fillPaint..color = const Color(0xFFE0F7FF),
      );
    }

    // Sky-bolt apex beacon.
    canvas.drawCircle(
      Offset(0, -r * 1.28),
      r * 0.15,
      _fillPaint..color = const Color(0xFFFFFFFF),
    );
  }

  static void _drawPrismLaser(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    double t,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, r * 0.09);

    // Swept refractive stabilizer wings.
    for (final side in const <double>[-1.0, 1.0]) {
      final wing = Path()
        ..moveTo(side * r * 0.16, r * 0.30)
        ..lineTo(side * r * 0.78, -r * 0.18)
        ..lineTo(side * r * 0.46, -r * 0.76)
        ..lineTo(side * r * 0.18, -r * 0.34)
        ..close();
      canvas.drawPath(wing, _fillPaint..color = darkHull);
      canvas.drawPath(wing, _strokePaint..color = steel);
    }

    // Central faceted triangular crystal prism.
    final crystal = Path()
      ..moveTo(0, -r * 1.18)
      ..lineTo(r * 0.36, -r * 0.34)
      ..lineTo(0, r * 0.24)
      ..lineTo(-r * 0.36, -r * 0.34)
      ..close();
    canvas.drawPath(
      crystal,
      _fillPaint..color = accent.withValues(alpha: 0.75),
    );
    canvas.drawPath(crystal, _strokePaint..color = const Color(0xFFFDF2F8));

    // Inner bright facet beam split.
    final pulse = 0.6 + 0.4 * math.sin(t * 5.0);
    _strokePaint
      ..color = Color.fromRGBO(255, 255, 255, pulse)
      ..strokeWidth = math.max(1.0, r * 0.10);
    canvas.drawLine(Offset(0, r * 0.16), Offset(0, -r * 1.12), _strokePaint);
  }

  static void _drawFocusBeam(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    double t,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.1, r * 0.10);

    // Heavy rear thermal sink block.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, r * 0.22),
          width: r * 0.94,
          height: r * 0.56,
        ),
        Radius.circular(r * 0.12),
      ),
      _fillPaint..color = darkHull,
    );

    // Articulated twin converging focusing caliper arms.
    for (final side in const <double>[-1.0, 1.0]) {
      final caliper = Path()
        ..moveTo(side * r * 0.32, r * 0.18)
        ..lineTo(side * r * 0.58, -r * 0.46)
        ..lineTo(side * r * 0.20, -r * 1.12)
        ..lineTo(side * r * 0.12, -r * 0.96)
        ..lineTo(side * r * 0.36, -r * 0.46)
        ..lineTo(side * r * 0.16, r * 0.08)
        ..close();
      canvas.drawPath(caliper, _fillPaint..color = steel);
      canvas.drawPath(
        caliper,
        _strokePaint..color = accent.withValues(alpha: 0.7),
      );
    }

    // Converging high-intensity focus lens orb.
    final lensR = r * (0.24 + 0.05 * math.sin(t * 7.0));
    final focusPos = Offset(0, -r * 0.54);
    canvas.drawCircle(
      focusPos,
      lensR * 1.35,
      _fillPaint..color = accent.withValues(alpha: 0.42),
    );
    canvas.drawCircle(focusPos, lensR, _fillPaint..color = accent);
    canvas.drawCircle(
      focusPos,
      lensR * 0.5,
      _fillPaint..color = const Color(0xFFFFFFFF),
    );
    _strokePaint
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = math.max(1.0, r * 0.09);
    canvas.drawLine(focusPos, Offset(0, -r * 1.18), _strokePaint);
  }

  static void _drawHivePod(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    double t,
    bool isJammed,
  ) {
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, r * 0.09);

    // Hexagonal chitinous carrier pod.
    final hex = Path();
    for (var i = 0; i < 6; i++) {
      final theta = -math.pi / 2 + i * (math.pi / 3);
      final px = math.cos(theta) * r * 0.76;
      final py = -r * 0.22 + math.sin(theta) * r * 0.82;
      if (i == 0) {
        hex.moveTo(px, py);
      } else {
        hex.lineTo(px, py);
      }
    }
    hex.close();
    canvas.drawPath(hex, _fillPaint..color = darkHull);
    canvas.drawPath(hex, _strokePaint..color = accent);

    // Chitin side pincer guards.
    for (final side in const <double>[-1.0, 1.0]) {
      final claw = Path()
        ..moveTo(side * r * 0.44, -r * 0.56)
        ..lineTo(side * r * 0.64, -r * 1.04)
        ..lineTo(side * r * 0.22, -r * 0.84)
        ..close();
      canvas.drawPath(claw, _fillPaint..color = steel);
    }

    // 3 Sequentially pulsing bio-drone honeycomb launch cells.
    final cells = <Offset>[
      Offset(0, -r * 0.56),
      Offset(-r * 0.28, -r * 0.06),
      Offset(r * 0.28, -r * 0.06),
    ];
    for (var i = 0; i < cells.length; i++) {
      final pulse = isJammed
          ? 0.3
          : 0.45 + 0.55 * math.max(0.0, math.sin(t * 4.5 - i * 1.2));
      canvas.drawCircle(
        cells[i],
        r * 0.18,
        _fillPaint..color = accent.withValues(alpha: pulse * 0.75),
      );
      canvas.drawCircle(
        cells[i],
        r * 0.09,
        _fillPaint..color = Color.fromRGBO(167, 243, 208, pulse),
      );
    }
  }

  static void _drawGravityVortex(
    Canvas canvas,
    double r,
    Color accent,
    Color darkHull,
    Color steel,
    double t,
    bool isJammed,
  ) {
    final spin = isJammed ? 0.5 : t * 2.8;
    final corePos = Offset(0, -r * 0.28);

    // Support yoke stanchions.
    _strokePaint
      ..color = steel
      ..strokeWidth = math.max(1.4, r * 0.12)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.miter;
    for (final side in const <double>[-1.0, 1.0]) {
      canvas.drawLine(
        Offset(side * r * 0.46, r * 0.34),
        Offset(side * r * 0.62, -r * 0.28),
        _strokePaint,
      );
    }

    // Dual counter-rotating gyroscopic containment rings.
    _strokePaint
      ..strokeCap = StrokeCap.butt
      ..strokeWidth = math.max(1.1, r * 0.10);
    for (final dir in const <double>[1.0, -1.0]) {
      canvas.save();
      canvas.translate(corePos.dx, corePos.dy);
      canvas.rotate(spin * dir + (dir > 0 ? 0.45 : -0.45));
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * 1.44, height: r * 0.58),
        _strokePaint..color = dir > 0 ? accent : const Color(0xFFDDD6FE),
      );
      canvas.restore();
    }

    // Black singularity core & bright accretion horizon rim.
    canvas.drawCircle(
      corePos,
      r * 0.36,
      _fillPaint..color = accent.withValues(alpha: 0.45),
    );
    canvas.drawCircle(
      corePos,
      r * 0.25,
      _fillPaint..color = const Color(0xFF04020C),
    );
    _strokePaint
      ..color = const Color(0xFFE9D5FF)
      ..strokeWidth = math.max(0.9, r * 0.08);
    canvas.drawCircle(corePos, r * 0.25, _strokePaint);
    canvas.drawCircle(corePos, r * 0.06, _fillPaint..color = darkHull);
  }

  static void _drawMuzzleFlash(
    Canvas canvas,
    double r,
    Color accent,
    double strength,
  ) {
    final flashY = -r * 1.24;
    final flashR = r * 0.55 * (0.6 + 0.4 * strength);
    final alpha = strength.clamp(0.0, 1.0);

    canvas.drawCircle(
      Offset(0, flashY),
      flashR,
      _fillPaint..color = accent.withValues(alpha: alpha * 0.45),
    );

    final star = Path()
      ..moveTo(0, flashY - flashR * 1.1)
      ..lineTo(flashR * 0.28, flashY - flashR * 0.22)
      ..lineTo(flashR * 0.9, flashY)
      ..lineTo(flashR * 0.22, flashY + flashR * 0.25)
      ..lineTo(0, flashY + flashR * 0.6)
      ..lineTo(-flashR * 0.22, flashY + flashR * 0.25)
      ..lineTo(-flashR * 0.9, flashY)
      ..lineTo(-flashR * 0.28, flashY - flashR * 0.22)
      ..close();
    canvas.drawPath(
      star,
      _fillPaint..color = Color.fromRGBO(255, 255, 255, alpha * 0.92),
    );
  }

  static void _drawJamStatic(Canvas canvas, double r, double t) {
    final jitter = ((t * 16).floor() % 2 == 0) ? r * 0.12 : -r * 0.12;
    _strokePaint
      ..color = const Color(0xFF7DD3FC)
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..strokeWidth = math.max(1.0, r * 0.09);

    final arc = Path()
      ..moveTo(-r * 0.55, -r * 0.35 + jitter)
      ..lineTo(-r * 0.15, -r * 0.05 - jitter)
      ..lineTo(r * 0.18, -r * 0.42 + jitter)
      ..lineTo(r * 0.55, -r * 0.10 - jitter);
    canvas.drawPath(arc, _strokePaint);
  }

  static Path _regularOctagon(Offset center, double radius) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final theta = i * (math.pi / 4) + (math.pi / 8);
      final px = center.dx + math.cos(theta) * radius;
      final py = center.dy + math.sin(theta) * radius;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
    return path;
  }

  static Path _sawbladePath(Offset center, double outerRadius, int teeth) {
    final path = Path();
    final innerRadius = outerRadius * 0.68;
    for (var i = 0; i < teeth; i++) {
      final a0 = (2 * math.pi * i) / teeth;
      final aMid = a0 + (math.pi / teeth) * 0.7;
      final pOuter = Offset(
        center.dx + math.cos(a0) * outerRadius,
        center.dy + math.sin(a0) * outerRadius,
      );
      final pInner = Offset(
        center.dx + math.cos(aMid) * innerRadius,
        center.dy + math.sin(aMid) * innerRadius,
      );
      if (i == 0) {
        path.moveTo(pOuter.dx, pOuter.dy);
      } else {
        path.lineTo(pOuter.dx, pOuter.dy);
      }
      path.lineTo(pInner.dx, pInner.dy);
    }
    path.close();
    return path;
  }
}
