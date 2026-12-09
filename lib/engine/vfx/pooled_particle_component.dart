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
  double _gravityY = 0.0;
  bool _diamondGlint = false;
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
    double gravityY = 0.0,
    bool diamondGlint = false,
  }) {
    _pool = pool;
    _released = false;
    position.setFrom(startPosition);
    _velocity = velocity;
    _color = color;
    _startRadius = radius;
    _lifetime = math.max(0.05, lifetimeSeconds);
    _gravityY = gravityY;
    _diamondGlint = diamondGlint;
    _age = 0.0;
    size.setValues(radius * 2, radius * 2);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0) {
      return;
    }
    _age += dt;
    if (_age >= _lifetime) {
      removeFromParent();
      return;
    }
    if (_gravityY != 0.0) {
      _velocity.y += _gravityY * dt;
    }
    position.addScaled(_velocity, dt);
    _velocity.scale(math.exp(-(_gravityY != 0.0 ? 2.2 : 5.0) * dt));
  }

  @override
  void render(Canvas canvas) {
    final t = (_age / _lifetime).clamp(0.0, 1.0);
    final alpha = 1.0 - t;
    final radius = _startRadius * (1.0 - 0.50 * t);
    final center = Offset(size.x / 2, size.y / 2);
    _paint.color = _color.withValues(alpha: alpha);
    if (_diamondGlint) {
      final path = Path()
        ..moveTo(center.dx, center.dy - radius * 1.35)
        ..lineTo(center.dx + radius * 0.9, center.dy)
        ..lineTo(center.dx, center.dy + radius * 1.35)
        ..lineTo(center.dx - radius * 0.9, center.dy)
        ..close();
      canvas.drawPath(path, _paint);
    } else {
      canvas.drawCircle(center, radius, _paint);
    }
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
    _gravityY = 0.0;
    _diamondGlint = false;
    _velocity.setZero();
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

  /// Current number of active checked-out particles.
  int get activeCount => _pool.activeCount;

  /// Total particle instances allocated by this pool.
  int get totalCreated => _pool.totalCreated;

  /// Total particle acquisitions requested from this pool.
  int get totalAcquires => _pool.totalAcquires;

  /// Number of particle acquisitions satisfied from idle pool stock.
  int get poolHits => _pool.poolHits;

  /// Peak concurrent active particles observed.
  int get peakActiveCount => _pool.peakActiveCount;

  /// Pool reuse hit rate in `[0.0, 1.0]`.
  double get hitRate => _pool.hitRate;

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

  /// Emits [count] golden diamond scrap glints arcing gently toward the dome.
  void spawnScrapGlint(
    World world, {
    required Vector2 origin,
    int count = 2,
    Color color = const Color(0xFFFFD166),
  }) {
    for (var i = 0; i < count; i++) {
      final vx = (_random.nextDouble() * 2.0 - 1.0) * 65.0;
      final vy = -55.0 - _random.nextDouble() * 45.0;
      final glint = _pool.acquire()
        ..configure(
          pool: this,
          startPosition: origin,
          velocity: Vector2(vx, vy),
          color: color,
          radius: 3.1,
          lifetimeSeconds: 0.44 + _random.nextDouble() * 0.14,
          gravityY: 290.0,
          diamondGlint: true,
        );
      world.add(glint);
    }
  }

  /// Returns [particle] to the internal pool.
  void release(SparkParticleComponent particle) => _pool.release(particle);

  /// Releases all cached pool references.
  void clear() => _pool.clear();
}
