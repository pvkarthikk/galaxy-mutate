import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

/// Transient procedural polyline beam used for railguns, lightning, sky bolts,
/// prism rays, and lock-on focus beams.
class BeamPolylineVfxComponent extends PositionComponent {
  /// Creates a fading polyline beam across [points].
  BeamPolylineVfxComponent({
    required this.points,
    required this.color,
    this.strokeWidth = 3.0,
    this.durationSeconds = 0.16,
  }) : super(position: Vector2.zero(), priority: 24);

  /// World-space vertices defining the beam path.
  final List<Vector2> points;

  /// Primary neon beam color.
  final Color color;

  /// Core beam stroke width.
  final double strokeWidth;

  /// Total lifetime before automatic removal.
  final double durationSeconds;

  double _age = 0.0;

  final Paint _glowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  final Paint _corePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void update(double dt) {
    super.update(dt);
    _age += dt;
    if (_age >= durationSeconds) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    if (points.length < 2) {
      return;
    }

    final alpha = (1.0 - _age / durationSeconds).clamp(0.0, 1.0);
    final path = Path()..moveTo(points.first.x, points.first.y);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].x, points[i].y);
    }

    _glowPaint
      ..color = color.withValues(alpha: alpha * 0.55)
      ..strokeWidth = strokeWidth * 2.4;
    _corePaint
      ..color = Color.lerp(
        color,
        const Color(0xFFFFFFFF),
        0.45,
      )!.withValues(alpha: alpha)
      ..strokeWidth = strokeWidth;

    canvas.drawPath(path, _glowPaint);
    canvas.drawPath(path, _corePaint);
  }
}

/// Expanding neon shockwave ring used for blasts, sky bolts, and reactions.
class ShockwaveRingComponent extends PositionComponent {
  /// Creates an expanding shockwave ring centered at [center].
  ShockwaveRingComponent({
    required Vector2 center,
    required this.color,
    this.startRadius = 8.0,
    this.endRadius = 60.0,
    this.durationSeconds = 0.28,
    this.strokeWidth = 3.0,
  }) : super(position: center, anchor: Anchor.center, priority: 23);

  /// Ring neon tint.
  final Color color;

  /// Initial ring radius.
  final double startRadius;

  /// Final ring radius.
  final double endRadius;

  /// Duration of expansion before removal.
  final double durationSeconds;

  /// Ring line width.
  final double strokeWidth;

  double _age = 0.0;

  final Paint _glowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  final Paint _ringPaint = Paint()..style = PaintingStyle.stroke;

  @override
  void update(double dt) {
    super.update(dt);
    _age += dt;
    if (_age >= durationSeconds) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final t = (_age / durationSeconds).clamp(0.0, 1.0);
    final eased = 1.0 - math.pow(1.0 - t, 2);
    final radius = startRadius + (endRadius - startRadius) * eased;
    final alpha = 1.0 - t;

    _glowPaint
      ..color = color.withValues(alpha: alpha * 0.5)
      ..strokeWidth = strokeWidth * 2.0;
    _ringPaint
      ..color = color.withValues(alpha: alpha)
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(Offset.zero, radius, _glowPaint);
    canvas.drawCircle(Offset.zero, radius, _ringPaint);
  }
}
