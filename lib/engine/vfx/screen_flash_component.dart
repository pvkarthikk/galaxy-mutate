import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';

/// Translucent radial screen-edge vignette and impact flash overlay rendered
/// inside [AegisHiveWorld] for heavy moments (Ultimates, Boss kills, Dome hits).
class ScreenFlashComponent extends PositionComponent {
  /// Creates a full-arena [ScreenFlashComponent].
  ScreenFlashComponent()
    : super(
        position: Vector2.zero(),
        size: Vector2(ArenaConstants.worldWidth, ArenaConstants.worldHeight),
        anchor: Anchor.topLeft,
        priority: 50,
      );

  static const Rect _arenaRect = Rect.fromLTWH(
    0,
    0,
    ArenaConstants.worldWidth,
    ArenaConstants.worldHeight,
  );

  Color _color = const Color(0xFF38BDF8);
  double _intensity = 0.0;
  double _duration = 0.20;
  double _remaining = 0.0;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _borderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6.0;

  /// Whether a screen flash is currently visible.
  bool get isActive => _remaining > 0.0 && _intensity > 0.0;

  /// Current normalized flash opacity in `[0.0, 1.0]`.
  double get currentAlpha =>
      isActive ? (_intensity * (_remaining / _duration)).clamp(0.0, 1.0) : 0.0;

  /// Triggers a decaying flash tinted with [color].
  void trigger({
    required Color color,
    double intensity = 0.24,
    double durationSeconds = 0.22,
  }) {
    if (intensity <= 0 || durationSeconds <= 0) {
      return;
    }
    _color = color;
    _intensity = math.max(currentAlpha, intensity.clamp(0.0, 0.55));
    _duration = math.max(0.06, durationSeconds);
    _remaining = _duration;
  }

  /// Advances flash decay by raw real-time [dt] (still decays during hit-stop).
  void tickRaw(double dt) {
    if (dt <= 0 || _remaining <= 0) {
      return;
    }
    _remaining = math.max(0.0, _remaining - dt);
    if (_remaining <= 0) {
      _intensity = 0.0;
    }
  }

  /// Resets any active flash state immediately.
  void reset() {
    _remaining = 0.0;
    _intensity = 0.0;
  }

  @override
  void render(Canvas canvas) {
    final alpha = currentAlpha;
    if (alpha <= 0.005) {
      return;
    }
    _fillPaint.color = _color.withValues(alpha: alpha * 0.45);
    canvas.drawRect(_arenaRect, _fillPaint);

    _borderPaint.color = _color.withValues(
      alpha: (alpha * 1.45).clamp(0.0, 0.85),
    );
    canvas.drawRect(_arenaRect.deflate(3.0), _borderPaint);
  }
}
