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
    this.jagged = false,
  }) : super(position: Vector2.zero(), priority: 24);

  /// World-space vertices defining the beam path.
  final List<Vector2> points;

  /// Primary neon beam color.
  final Color color;

  /// Core beam stroke width.
  final double strokeWidth;

  /// Total lifetime before automatic removal.
  final double durationSeconds;

  /// Whether segments subdivide into crackling electric lightning jitter.
  final bool jagged;

  double _age = 0.0;

  final Paint _glowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  final Paint _midPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  final Paint _corePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  final Paint _flarePaint = Paint()..style = PaintingStyle.fill;

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0) {
      return;
    }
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
    final path = jagged ? _buildJaggedPath() : _buildSmoothPath();

    _glowPaint
      ..color = color.withValues(alpha: alpha * 0.55)
      ..strokeWidth = strokeWidth * 2.6;
    _midPaint
      ..color = color.withValues(alpha: alpha * 0.90)
      ..strokeWidth = strokeWidth * 1.15;
    _corePaint
      ..color = Color.lerp(
        color,
        const Color(0xFFFFFFFF),
        0.72,
      )!.withValues(alpha: alpha)
      ..strokeWidth = math.max(1.0, strokeWidth * 0.55);

    canvas.drawPath(path, _glowPaint);
    canvas.drawPath(path, _midPaint);
    canvas.drawPath(path, _corePaint);

    // Impact flare nodes at intermediate/end strike vertices.
    final endPt = Offset(points.last.x, points.last.y);
    canvas.drawCircle(
      endPt,
      strokeWidth * 1.4,
      _flarePaint..color = color.withValues(alpha: alpha * 0.45),
    );
    canvas.drawCircle(
      endPt,
      strokeWidth * 0.75,
      _flarePaint..color = Color.fromRGBO(255, 255, 255, alpha * 0.9),
    );
  }

  Path _buildSmoothPath() {
    final path = Path()..moveTo(points.first.x, points.first.y);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].x, points[i].y);
    }
    return path;
  }

  Path _buildJaggedPath() {
    final path = Path()..moveTo(points.first.x, points.first.y);
    final frameSeed = (_age * 26.0).floor();
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      final dx = b.x - a.x;
      final dy = b.y - a.y;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist <= 10.0) {
        path.lineTo(b.x, b.y);
        continue;
      }
      final perpX = -dy / dist;
      final perpY = dx / dist;
      final steps = math.min(18, math.max(2, (dist / 14.0).round()));
      final amp = math.min(9.0, 3.0 + strokeWidth * 1.2);
      for (var s = 1; s < steps; s++) {
        final t = s / steps;
        final hash = math.sin((i * 31.7 + s * 17.3 + frameSeed * 13.1) * 1.618);
        final offset = hash * amp;
        path.lineTo(
          a.x + dx * t + perpX * offset,
          a.y + dy * t + perpY * offset,
        );
      }
      path.lineTo(b.x, b.y);
    }
    return path;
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
    if (dt <= 0) {
      return;
    }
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
