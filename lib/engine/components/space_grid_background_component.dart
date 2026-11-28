import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';

/// Procedural dark-space grid, starfield, and arena framing for Aegis Hive.
class SpaceGridBackgroundComponent extends PositionComponent {
  /// Creates a fixed-size procedural background covering the 450x800 arena.
  SpaceGridBackgroundComponent()
    : _stars = _generateStars(),
      super(
        position: Vector2.zero(),
        size: Vector2(ArenaConstants.worldWidth, ArenaConstants.worldHeight),
        anchor: Anchor.topLeft,
      );

  static const Rect _arenaRect = Rect.fromLTWH(
    0,
    0,
    ArenaConstants.worldWidth,
    ArenaConstants.worldHeight,
  );

  static const Rect _frameRect = Rect.fromLTWH(
    1,
    1,
    ArenaConstants.worldWidth - 2,
    ArenaConstants.worldHeight - 2,
  );

  final List<({Offset position, double radius, int tier})> _stars;

  final Paint _backgroundPaint = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF050814), Color(0xFF0A1328)],
    ).createShader(_arenaRect);

  final Paint _gridPaint = Paint()
    ..color = const Color(0x1826D7FF)
    ..strokeWidth = 1.0;

  final Paint _horizonGlowPaint = Paint()
    ..color = const Color(0x2838BDF8)
    ..strokeWidth = 3.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

  final Paint _horizonLinePaint = Paint()
    ..color = const Color(0x6638BDF8)
    ..strokeWidth = 1.25;

  final Paint _borderGlowPaint = Paint()
    ..color = const Color(0x3326D7FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

  final Paint _borderPaint = Paint()
    ..color = const Color(0x6626D7FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.25;

  final List<Paint> _starPaints = [
    Paint()..color = const Color(0x33CFE9FF),
    Paint()..color = const Color(0x66CFE9FF),
    Paint()..color = const Color(0xAA7CE8FF),
  ];

  static List<({Offset position, double radius, int tier})> _generateStars() {
    final rng = math.Random(42);
    return List.unmodifiable(
      List.generate(56, (_) {
        return (
          position: Offset(
            rng.nextDouble() * ArenaConstants.worldWidth,
            rng.nextDouble() * ArenaConstants.worldHeight,
          ),
          radius: 0.7 + rng.nextDouble() * 1.1,
          tier: rng.nextInt(3),
        );
      }),
    );
  }

  @override
  void render(Canvas canvas) {
    canvas.drawRect(_arenaRect, _backgroundPaint);

    for (final star in _stars) {
      canvas.drawCircle(star.position, star.radius, _starPaints[star.tier]);
    }

    for (
      double x = ArenaConstants.gridCellSize;
      x < ArenaConstants.worldWidth;
      x += ArenaConstants.gridCellSize
    ) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, ArenaConstants.worldHeight),
        _gridPaint,
      );
    }

    for (
      double y = ArenaConstants.gridCellSize;
      y < ArenaConstants.worldHeight;
      y += ArenaConstants.gridCellSize
    ) {
      canvas.drawLine(
        Offset(0, y),
        Offset(ArenaConstants.worldWidth, y),
        _gridPaint,
      );
    }

    const domeLeft = Offset(0, ArenaConstants.domeTopY);
    const domeRight = Offset(
      ArenaConstants.worldWidth,
      ArenaConstants.domeTopY,
    );
    canvas.drawLine(domeLeft, domeRight, _horizonGlowPaint);
    canvas.drawLine(domeLeft, domeRight, _horizonLinePaint);

    canvas.drawRect(_frameRect, _borderGlowPaint);
    canvas.drawRect(_frameRect, _borderPaint);
  }
}
