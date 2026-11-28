import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../pooling/object_pool.dart';

/// Pooled spark particle rendered procedurally on impact or detonation.
class SparkParticleComponent extends PositionComponent {
  /// Creates an unconfigured [SparkParticleComponent] for pooling.
  SparkParticleComponent() : super(anchor: Anchor.center, priority: 25);

  ParticlePool? _pool;
  bool _released = true;

  Vector2 _velocity = Vector2.zero();
  double _age = 0.0;
  double _lifetime = 0.25;
  double _startRadius = 3.0;
  Color _color = const Color(0xFFFFFFFF);
  final Paint _paint = Paint()..style = PaintingStyle.fill;

  /// Reconfigures this pooled particle before mounting into the world.
  void configure({
    required ParticlePool pool,
    required Vector2 startPosition,
    required Vector2 velocity,
    required Color color,
    double radius = 3.0,
    double lifetimeSeconds = 0.25,
  }) {
    _pool = pool;
    _released = false;
    position.setFrom(startPosition);
    _velocity = velocity;
    _color = color;
    _startRadius = radius;
    _lifetime = math.max(0.05, lifetimeSeconds);
    _age = 0.0;
    size.setValues(radius * 2, radius * 2);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _age += dt;
    if (_age >= _lifetime) {
      removeFromParent();
      return;
    }
    position.addScaled(_velocity, dt);
    _velocity.scale(0.92);
  }

  @override
  void render(Canvas canvas) {
    final t = (_age / _lifetime).clamp(0.0, 1.0);
    final alpha = 1.0 - t;
    final radius = _startRadius * (1.0 - 0.55 * t);
    _paint.color = _color.withValues(alpha: alpha);
    canvas.drawCircle(Offset(size.x / 2, size.y / 2), radius, _paint);
  }

  @override
  void onRemove() {
    if (!_released && _pool != null) {
      _released = true;
      _pool!.release(this);
    }
    super.onRemove();
  }
}

/// Object pool managing reusable [SparkParticleComponent] instances.
class ParticlePool {
  /// Creates a [ParticlePool] bounded to [maxCapacity] particles.
  ParticlePool({int maxCapacity = 180})
    : _pool = ObjectPool<SparkParticleComponent>(
        factory: SparkParticleComponent.new,
        maxCapacity: maxCapacity,
      );

  final ObjectPool<SparkParticleComponent> _pool;
  final math.Random _random = math.Random(17);

  /// Current number of idle pooled particles.
  int get pooledCount => _pool.pooledCount;

  /// Emits [count] radial sparks at [origin] into [world].
  void spawnBurst(
    World world, {
    required Vector2 origin,
    required Color color,
    int count = 5,
    double speed = 110.0,
    double radius = 2.8,
  }) {
    for (var i = 0; i < count; i++) {
      final angle =
          (2 * math.pi * i / count) + (_random.nextDouble() - 0.5) * 0.45;
      final velocity = Vector2(
        math.cos(angle) * speed,
        math.sin(angle) * speed,
      );
      final spark = _pool.acquire()
        ..configure(
          pool: this,
          startPosition: origin,
          velocity: velocity,
          color: color,
          radius: radius,
          lifetimeSeconds: 0.22 + _random.nextDouble() * 0.12,
        );
      world.add(spark);
    }
  }

  /// Returns [particle] to the internal pool.
  void release(SparkParticleComponent particle) => _pool.release(particle);

  /// Releases all cached pool references.
  void clear() => _pool.clear();
}
