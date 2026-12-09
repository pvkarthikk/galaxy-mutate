import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../aegis_hive_game.dart';

/// Procedural dark-space grid, starfield, and tap catcher to clear Force Focus.
class SpaceGridBackgroundComponent extends PositionComponent
    with HasGameReference<AegisHiveGame>, TapCallbacks {
  /// Creates a fixed-size procedural background covering the 450x800 arena.
  SpaceGridBackgroundComponent()
    : _stars = _generateStars(),
      super(
        position: Vector2.zero(),
        size: Vector2(ArenaConstants.worldWidth, ArenaConstants.worldHeight),
        anchor: Anchor.topLeft,
        priority: -10,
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

  final List<({double x, double y, double radius, double speed, int tier})>
  _stars;
  double _timeSeconds = 0.0;

  final Paint _backgroundPaint = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF030612), Color(0xFF071128), Color(0xFF0A1934)],
    ).createShader(_arenaRect);

  final Paint _nebulaLeftPaint = Paint()
    ..shader = const RadialGradient(
      colors: [Color(0x284338CA), Color(0x004338CA)],
    ).createShader(Rect.fromCircle(center: const Offset(75, 190), radius: 220));

  final Paint _nebulaRightPaint = Paint()
    ..shader =
        const RadialGradient(colors: [Color(0x22BE185D), Color(0x00BE185D)])
            .createShader(
              Rect.fromCircle(center: const Offset(375, 340), radius: 210),
            );

  final Paint _riftGlowPaint = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0x55FB7185), Color(0x18D946EF), Color(0x00000000)],
    ).createShader(const Rect.fromLTWH(0, 0, ArenaConstants.worldWidth, 34));

  final Paint _gridPaint = Paint()
    ..color = const Color(0x1426D7FF)
    ..strokeWidth = 0.9;

  final Paint _borderGlowPaint = Paint()
    ..color = const Color(0x3326D7FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

  final Paint _borderPaint = Paint()
    ..color = const Color(0x6626D7FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.25;

  final Paint _starPaint = Paint()..style = PaintingStyle.fill;

  static List<({double x, double y, double radius, double speed, int tier})>
  _generateStars() {
    final rng = math.Random(42);
    return List.unmodifiable(
      List.generate(64, (_) {
        final tier = rng.nextInt(3);
        return (
          x: rng.nextDouble() * ArenaConstants.worldWidth,
          y: rng.nextDouble() * ArenaConstants.worldHeight,
          radius: 0.65 + rng.nextDouble() * 1.15,
          speed: 3.5 + tier * 4.5,
          tier: tier,
        );
      }),
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0 || game.isSimulationPaused) {
      return;
    }
    _timeSeconds += dt;
  }

  @override
  void onTapDown(TapDownEvent event) {
    game.handleArenaBackgroundTap(event.localPosition);
    event.handled = true;
  }

  @override
  void render(Canvas canvas) {
    canvas.drawRect(_arenaRect, _backgroundPaint);
    canvas.drawRect(_arenaRect, _nebulaLeftPaint);
    canvas.drawRect(_arenaRect, _nebulaRightPaint);

    for (var i = 0; i < _stars.length; i++) {
      final star = _stars[i];
      final dy =
          (star.y + _timeSeconds * star.speed) % ArenaConstants.worldHeight;
      final twinkle = 0.55 + 0.45 * math.sin(_timeSeconds * 2.4 + i * 1.3);
      final baseAlpha = switch (star.tier) {
        0 => 0.24,
        1 => 0.45,
        _ => 0.72,
      };
      _starPaint.color = const Color(0xFFCFE9FF)
          .withValues(alpha: baseAlpha * twinkle);
      canvas.drawCircle(Offset(star.x, dy), star.radius, _starPaint);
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

    // Subtle Hive Breach Rift wash along the top enemy entry threshold.
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, ArenaConstants.worldWidth, 34),
      _riftGlowPaint,
    );

    canvas.drawRect(_frameRect, _borderGlowPaint);
    canvas.drawRect(_frameRect, _borderPaint);
  }
}
