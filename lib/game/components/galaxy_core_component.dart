import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

/// Animated galaxy core component rendered with procedural canvas shapes.
class GalaxyCoreComponent extends PositionComponent {
  /// Creates a rotating galaxy core with an orbiting satellite.
  GalaxyCoreComponent({
    super.position,
    this.coreRadius = 48.0,
    this.rotationSpeed = 0.75,
  }) : super(size: Vector2.all(coreRadius * 3), anchor: Anchor.center);

  /// Radius of the inner glowing core circle.
  final double coreRadius;

  /// Angular velocity in radians per second.
  final double rotationSpeed;

  final Paint _glowPaint = Paint()
    ..color = const Color(0x5548B8FF)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);

  final Paint _corePaint = Paint()..color = const Color(0xFF48B8FF);

  final Paint _orbitPaint = Paint()
    ..color = const Color(0x66A9D6FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  final Paint _satellitePaint = Paint()..color = const Color(0xFFFFD166);

  @override
  void update(double dt) {
    super.update(dt);
    angle += rotationSpeed * dt;
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final orbitRadius = coreRadius * 1.25;

    canvas.drawCircle(center, coreRadius * 0.85, _glowPaint);
    canvas.drawCircle(center, coreRadius * 0.55, _corePaint);
    canvas.drawCircle(center, orbitRadius, _orbitPaint);
    canvas.drawCircle(
      Offset(center.dx + orbitRadius, center.dy),
      coreRadius * 0.14,
      _satellitePaint,
    );
  }
}
