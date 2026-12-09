import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../pooling/object_pool.dart';

/// Pooled floating damage number or reaction callout rendered in the Flame world.
class FloatingCalloutComponent extends PositionComponent {
  /// Creates an unconfigured [FloatingCalloutComponent] for pooling.
  FloatingCalloutComponent() : super(anchor: Anchor.center, priority: 35);

  FloatingCalloutPool? _pool;
  bool _released = true;

  String _text = '';
  Color _color = const Color(0xFFFFFFFF);
  double _fontSize = 11.5;
  double _riseSpeed = 42.0;
  double _duration = 0.60;
  double _popScale = 1.28;
  double _age = 0.0;
  int _lastAlphaBucket = -1;

  final TextPainter _painter = TextPainter(
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
  );

  /// Reconfigures this pooled callout before mounting into [world].
  void configure({
    required FloatingCalloutPool pool,
    required String text,
    required Vector2 startPosition,
    required Color color,
    double fontSize = 11.5,
    double durationSeconds = 0.60,
    double riseSpeed = 42.0,
    double popScale = 1.28,
  }) {
    _pool = pool;
    _released = false;
    _text = text;
    _color = color;
    _fontSize = fontSize;
    _duration = math.max(0.15, durationSeconds);
    _riseSpeed = riseSpeed;
    _popScale = popScale.clamp(1.0, 1.75);
    _age = 0.0;
    _lastAlphaBucket = -1;
    position.setFrom(startPosition);
    _layoutForAlpha(1.0);
    size.setValues(_painter.width, _painter.height);
  }

  void _layoutForAlpha(double alpha) {
    final bucket = (alpha.clamp(0.0, 1.0) * 10).round();
    if (bucket == _lastAlphaBucket) {
      return;
    }
    _lastAlphaBucket = bucket;
    final effectiveAlpha = (bucket / 10.0).clamp(0.0, 1.0);
    _painter.text = TextSpan(
      text: _text,
      style: TextStyle(
        color: _color.withValues(alpha: effectiveAlpha),
        fontSize: _fontSize,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.4,
        shadows: <Shadow>[
          Shadow(
            color: const Color(0xFF050814).withValues(alpha: effectiveAlpha),
            blurRadius: 3.0,
          ),
        ],
      ),
    );
    _painter.layout();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0) {
      return;
    }
    _age += dt;
    if (_age >= _duration) {
      removeFromParent();
      return;
    }
    final t = (_age / _duration).clamp(0.0, 1.0);
    // Punchy initial launch decelerating smoothly as the callout hangs briefly.
    position.y -= _riseSpeed * (1.18 - 0.80 * t) * dt;
  }

  @override
  void render(Canvas canvas) {
    final t = (_age / _duration).clamp(0.0, 1.0);
    // Fade stays bright through the first half before dissolving smoothly.
    final alpha = t < 0.45 ? 1.0 : (1.0 - (t - 0.45) / 0.55).clamp(0.0, 1.0);
    _layoutForAlpha(alpha);

    // Quick pop-in overshoot (0.72 -> _popScale -> 1.0) in the first 18% of life.
    final double scale;
    if (t < 0.08) {
      final p = t / 0.08;
      scale = 0.72 + (_popScale - 0.72) * p;
    } else if (t < 0.22) {
      final p = (t - 0.08) / 0.14;
      scale = _popScale + (1.0 - _popScale) * p;
    } else {
      scale = 1.0;
    }

    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);
    canvas.scale(scale, scale);
    _painter.paint(canvas, Offset(-size.x / 2, -size.y / 2));
    canvas.restore();
  }

  @override
  void onRemove() {
    final pool = _pool;
    if (!_released && pool != null) {
      _released = true;
      pool.release(this);
    }
    _pool = null;
    _age = 0.0;
    _text = '';
    _lastAlphaBucket = -1;
    super.onRemove();
  }
}

/// Bounded object pool managing reusable [FloatingCalloutComponent] instances.
class FloatingCalloutPool {
  /// Creates a [FloatingCalloutPool] bounded to [maxCapacity].
  FloatingCalloutPool({int maxCapacity = 48})
    : _pool = ObjectPool<FloatingCalloutComponent>(
        factory: FloatingCalloutComponent.new,
        maxCapacity: maxCapacity,
      );

  final ObjectPool<FloatingCalloutComponent> _pool;

  /// Number of idle callouts currently held in the pool.
  int get pooledCount => _pool.pooledCount;

  /// Number of active checked-out callouts.
  int get activeCount => _pool.activeCount;

  /// Total callout instances allocated by this pool.
  int get totalCreated => _pool.totalCreated;

  /// Total callout acquisitions requested from this pool.
  int get totalAcquires => _pool.totalAcquires;

  /// Number of callout acquisitions satisfied from idle pool stock.
  int get poolHits => _pool.poolHits;

  /// Peak concurrent active callouts observed.
  int get peakActiveCount => _pool.peakActiveCount;

  /// Pool reuse hit rate in `[0.0, 1.0]`.
  double get hitRate => _pool.hitRate;

  /// Spawns a rising callout [text] at [origin] in [world].
  void spawnCallout(
    World world, {
    required String text,
    required Vector2 origin,
    required Color color,
    double fontSize = 11.5,
    double durationSeconds = 0.60,
    double riseSpeed = 42.0,
    double popScale = 1.28,
  }) {
    final callout = _pool.acquire()
      ..configure(
        pool: this,
        text: text,
        startPosition: origin,
        color: color,
        fontSize: fontSize,
        durationSeconds: durationSeconds,
        riseSpeed: riseSpeed,
        popScale: popScale,
      );
    world.add(callout);
  }

  /// Returns [callout] back to the pool.
  void release(FloatingCalloutComponent callout) => _pool.release(callout);

  /// Clears all pooled references on disposal.
  void clear() => _pool.clear();
}
