import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/element_type.dart';
import '../../domain/combat/hit_event.dart';
import '../../domain/combat/run_state.dart';
import '../../domain/combat/status_effect.dart';
import '../../domain/weapons/weapon_id.dart';
import '../aegis_hive_game.dart';
import '../entities/enemy_component.dart';
import '../pooling/object_pool.dart';
import '../weapons/turret_component.dart';
import 'beam_vfx_component.dart';
import 'hazard_zone_component.dart';

/// Mechanical behavior archetypes for pooled [WeaponProjectileComponent]s.
enum ProjectileKind { pellet, sawblade, missile, wasp, miniPayload }

/// Reusable pooled projectile supporting pellets, sawblades, missiles, wasps,
/// and donated synergy mini-payloads.
class WeaponProjectileComponent extends PositionComponent
    with HasGameReference<AegisHiveGame> {
  /// Creates an idle [WeaponProjectileComponent] for pooling.
  WeaponProjectileComponent() : super(anchor: Anchor.center, priority: 16);

  ProjectilePool? _pool;
  bool _released = true;

  ProjectileKind _kind = ProjectileKind.pellet;
  ElementType _element = ElementType.kinetic;
  WeaponId? _sourceWeaponId;
  StatusTag _statusTag = StatusTag.fractured;

  final Vector2 _velocity = Vector2.zero();
  final Vector2 _prevPosition = Vector2.zero();
  double _speed = 420.0;
  double _damage = 12.0;
  double _critChance = 0.1;
  double _critMultiplier = 1.6;
  double _statusDuration = 3.0;
  double _statusPotency = 1.0;
  double _hitRadius = 6.0;
  double _areaRadius = 40.0;
  double _specialPower = 20.0;
  int _bouncesRemaining = 0;
  bool _dropMineOnHit = false;
  bool _canSplit = false;
  int _recursionDepth = 0;
  double _lifetime = 4.0;
  double _age = 0.0;
  double _trailTimer = 0.0;
  EnemyComponent? _targetEnemy;
  TurretComponent? _ownerTurret;
  int? _ownerGeneration;

  final Map<String, double> _hitCooldownByEnemy = <String, double>{};

  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;

  /// Configures all projectile fields prior to adding to [World].
  void configure({
    required ProjectilePool pool,
    required ProjectileKind kind,
    required ElementType element,
    required WeaponId? sourceWeaponId,
    required StatusTag statusTag,
    required Vector2 startPosition,
    required Vector2 velocity,
    required double speed,
    required double damage,
    required double critChance,
    required double critMultiplier,
    required double statusDuration,
    required double statusPotency,
    double hitRadius = 6.0,
    double areaRadius = 44.0,
    double specialPower = 20.0,
    int bouncesRemaining = 0,
    bool dropMineOnHit = false,
    bool canSplit = false,
    int recursionDepth = 0,
    double lifetimeSeconds = 4.0,
    EnemyComponent? targetEnemy,
    TurretComponent? ownerTurret,
    int? ownerGeneration,
  }) {
    _pool = pool;
    _released = false;
    _kind = kind;
    _element = element;
    _sourceWeaponId = sourceWeaponId;
    _statusTag = statusTag;
    position.setFrom(startPosition);
    _prevPosition.setFrom(startPosition);
    _velocity.setFrom(velocity);
    _speed = speed;
    _damage = damage;
    _critChance = critChance;
    _critMultiplier = critMultiplier;
    _statusDuration = statusDuration;
    _statusPotency = statusPotency;
    _hitRadius = hitRadius;
    _areaRadius = areaRadius;
    _specialPower = specialPower;
    _bouncesRemaining = bouncesRemaining;
    _dropMineOnHit = dropMineOnHit;
    _canSplit = canSplit;
    _recursionDepth = recursionDepth;
    _lifetime = lifetimeSeconds;
    _age = 0.0;
    _trailTimer = 0.0;
    _targetEnemy = targetEnemy;
    _ownerTurret = ownerTurret;
    _ownerGeneration = ownerGeneration;
    _hitCooldownByEnemy.clear();

    final dim = math.max(hitRadius * 2.4, 12.0);
    size.setValues(dim, dim);
    angle = math.atan2(_velocity.y, _velocity.x) + math.pi / 2;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0 || game.isSimulationPaused) {
      return;
    }

    if (game.runState.status != RunStatus.active) {
      removeFromParent();
      return;
    }

    final owner = _ownerTurret;
    if (owner != null &&
        (!owner.isMounted ||
            owner.isRemoving ||
            (_ownerGeneration != null &&
                owner.weaponGeneration != _ownerGeneration))) {
      removeFromParent();
      return;
    }

    _age += dt;
    if (_age >= _lifetime) {
      removeFromParent();
      return;
    }

    if (_hitCooldownByEnemy.isNotEmpty) {
      for (final id in _hitCooldownByEnemy.keys.toList()) {
        final next = _hitCooldownByEnemy[id]! - dt;
        if (next <= 0) {
          _hitCooldownByEnemy.remove(id);
        } else {
          _hitCooldownByEnemy[id] = next;
        }
      }
    }

    if (_kind == ProjectileKind.missile ||
        _kind == ProjectileKind.wasp ||
        _kind == ProjectileKind.miniPayload) {
      _steerTowardTarget();
    }

    _prevPosition.setFrom(position);
    position.addScaled(_velocity, dt);

    if (_kind == ProjectileKind.sawblade) {
      angle += 10.0 * dt;
      game.revealCloakedEnemiesNear(position, _areaRadius);
      _handleSawbladeWallBounce();
      _trailTimer += dt;
      if (_trailTimer >= 0.28) {
        _trailTimer = 0.0;
        game.world.add(
          HazardZoneComponent(
            kind: HazardZoneKind.napalmZone,
            center: position.clone(),
            element: ElementType.thermal,
            sourceWeaponId: _sourceWeaponId,
            radius: _areaRadius * 0.65,
            damage: _damage * 0.22,
            durationSeconds: 1.4,
            statusDurationSeconds: _statusDuration * 0.7,
            statusPotency: _statusPotency,
            recursionDepth: _recursionDepth,
          ),
        );
      }
    } else {
      angle = math.atan2(_velocity.y, _velocity.x) + math.pi / 2;
    }

    for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      if (_hitCooldownByEnemy.containsKey(enemy.enemyId)) {
        continue;
      }
      final combined = _hitRadius + enemy.stats.radius;
      if (_distancePointToSegmentSquared(
            enemy.position,
            _prevPosition,
            position,
          ) <=
          combined * combined) {
        _onHitEnemy(enemy);
        if (!isMounted || isRemoving) {
          return;
        }
      }
    }

    if (position.x < -30 ||
        position.x > ArenaConstants.worldWidth + 30 ||
        position.y < -40 ||
        position.y > ArenaConstants.worldHeight + 30) {
      removeFromParent();
    }
  }

  static double _distancePointToSegmentSquared(
    Vector2 p,
    Vector2 a,
    Vector2 b,
  ) {
    final abx = b.x - a.x;
    final aby = b.y - a.y;
    final lenSq = abx * abx + aby * aby;
    if (lenSq <= 1e-6) {
      final dx = p.x - a.x;
      final dy = p.y - a.y;
      return dx * dx + dy * dy;
    }
    final t = (((p.x - a.x) * abx + (p.y - a.y) * aby) / lenSq).clamp(0.0, 1.0);
    final projX = a.x + abx * t;
    final projY = a.y + aby * t;
    final dx = p.x - projX;
    final dy = p.y - projY;
    return dx * dx + dy * dy;
  }

  void _steerTowardTarget() {
    var target = _targetEnemy;
    if (target == null || !target.isMounted || target.isDead) {
      target = _findNearestEnemy();
      _targetEnemy = target;
    }
    if (target == null) {
      return;
    }
    final desired = target.position - position;
    if (desired.length2 > 1e-6) {
      _velocity
        ..setFrom(desired)
        ..normalize()
        ..scale(_speed);
    }
  }

  EnemyComponent? _findNearestEnemy() {
    EnemyComponent? best;
    var bestDistSq = double.infinity;
    for (final enemy in game.activeEnemies) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      final d2 = enemy.position.distanceToSquared(position);
      if (d2 < bestDistSq) {
        bestDistSq = d2;
        best = enemy;
      }
    }
    return best;
  }

  void _handleSawbladeWallBounce() {
    if (position.x <= _hitRadius && _velocity.x < 0) {
      if (_bouncesRemaining > 0) {
        _bouncesRemaining--;
        position.x = _hitRadius;
        _velocity.x = -_velocity.x;
      } else {
        removeFromParent();
      }
    } else if (position.x >= ArenaConstants.worldWidth - _hitRadius &&
        _velocity.x > 0) {
      if (_bouncesRemaining > 0) {
        _bouncesRemaining--;
        position.x = ArenaConstants.worldWidth - _hitRadius;
        _velocity.x = -_velocity.x;
      } else {
        removeFromParent();
      }
    }

    if (position.y <= _hitRadius && _velocity.y < 0) {
      if (_bouncesRemaining > 0) {
        _bouncesRemaining--;
        position.y = _hitRadius;
        _velocity.y = -_velocity.y;
      } else {
        removeFromParent();
      }
    }
  }

  void _onHitEnemy(EnemyComponent enemy) {
    final request = DamageRequest(
      targetEnemyId: enemy.enemyId,
      baseDamage: _damage,
      element: _element,
      sourceWeaponId: _sourceWeaponId,
      critChance: _critChance,
      critMultiplier: _critMultiplier,
      appliedStatusTag: _statusTag,
      statusDurationSeconds: _statusDuration,
      statusPotency: _statusPotency,
      recursionDepth: _recursionDepth,
      targetX: enemy.position.x,
      targetY: enemy.position.y,
    );

    switch (_kind) {
      case ProjectileKind.pellet:
        enemy.applyHit(request);
        enemy.applyKnockback(_specialPower);
        if (_dropMineOnHit) {
          game.world.add(
            HazardZoneComponent(
              kind: HazardZoneKind.shrapnelMine,
              center: position.clone(),
              element: ElementType.kinetic,
              sourceWeaponId: _sourceWeaponId,
              radius: _areaRadius,
              damage: _damage * 1.15,
              durationSeconds: 3.5,
              statusDurationSeconds: _statusDuration,
              statusPotency: _statusPotency,
              recursionDepth: _recursionDepth,
            ),
          );
        }
        removeFromParent();

      case ProjectileKind.sawblade:
        enemy.applyHit(request);
        _hitCooldownByEnemy[enemy.enemyId] = 0.24;
        game.particlePool.spawnBurst(
          game.world,
          origin: position,
          color: const Color(0xFFFF8C42),
          count: 4,
        );
        if (_bouncesRemaining > 0) {
          _bouncesRemaining--;
          _velocity.x = -_velocity.x;
        } else {
          removeFromParent();
        }

      case ProjectileKind.missile:
        _explodeMissile(enemy.position);
        removeFromParent();

      case ProjectileKind.wasp:
        final hit = enemy.applyHit(request);
        if (hit.isKill && _canSplit) {
          _spawnSplitWasps(enemy.position);
        }
        removeFromParent();

      case ProjectileKind.miniPayload:
        enemy.applyHit(request);
        removeFromParent();
    }
  }

  void _explodeMissile(Vector2 impactPos) {
    final radiusSq = _areaRadius * _areaRadius;
    for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      final combined = _areaRadius + enemy.stats.radius;
      if (enemy.position.distanceToSquared(impactPos) <=
          math.max(radiusSq, combined * combined * 0.7)) {
        enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: _damage,
            element: _element,
            sourceWeaponId: _sourceWeaponId,
            critChance: _critChance,
            critMultiplier: _critMultiplier,
            appliedStatusTag: _statusTag,
            statusDurationSeconds: _statusDuration,
            statusPotency: _statusPotency,
            recursionDepth: _recursionDepth,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
      }
    }

    game.world.add(
      ShockwaveRingComponent(
        center: impactPos.clone(),
        color: const Color(0xFFFF6B35),
        startRadius: 8.0,
        endRadius: _areaRadius,
        durationSeconds: 0.24,
      ),
    );
    game.world.add(
      HazardZoneComponent(
        kind: HazardZoneKind.napalmZone,
        center: impactPos.clone(),
        element: ElementType.thermal,
        sourceWeaponId: _sourceWeaponId,
        radius: _areaRadius * 0.75,
        damage: _damage * 0.25,
        durationSeconds: _specialPower,
        statusDurationSeconds: _statusDuration,
        statusPotency: _statusPotency,
        recursionDepth: _recursionDepth,
      ),
    );
  }

  void _spawnSplitWasps(Vector2 origin) {
    final splitCount = _specialPower.round().clamp(1, 2);
    for (var i = 0; i < splitCount; i++) {
      final spreadAngle = -math.pi / 2 + (i == 0 ? -0.6 : 0.6);
      final dir = Vector2(math.cos(spreadAngle), math.sin(spreadAngle));
      final miniWasp = _pool!.acquire()
        ..configure(
          pool: _pool!,
          kind: ProjectileKind.wasp,
          element: _element,
          sourceWeaponId: _sourceWeaponId,
          statusTag: _statusTag,
          startPosition: origin,
          velocity: dir * _speed,
          speed: _speed,
          damage: _damage * 0.70,
          critChance: _critChance,
          critMultiplier: _critMultiplier,
          statusDuration: _statusDuration,
          statusPotency: _statusPotency,
          hitRadius: 5.0,
          areaRadius: _areaRadius,
          specialPower: 0.0,
          canSplit: false,
          recursionDepth: _recursionDepth,
          lifetimeSeconds: 3.0,
          ownerTurret: _ownerTurret,
          ownerGeneration: _ownerGeneration,
        );
      game.world.add(miniWasp);
    }
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final color = AegisHiveGame.colorForElement(_element);

    switch (_kind) {
      case ProjectileKind.pellet:
        // Tapered high-velocity kinetic plasma tracer (facing -Y in local space).
        final outer = Path()
          ..moveTo(center.dx, center.dy - 7.5)
          ..lineTo(center.dx + 3.0, center.dy)
          ..lineTo(center.dx, center.dy + 9.0)
          ..lineTo(center.dx - 3.0, center.dy)
          ..close();
        canvas.drawPath(
          outer,
          _fillPaint..color = color.withValues(alpha: 0.45),
        );
        final core = Path()
          ..moveTo(center.dx, center.dy - 6.0)
          ..lineTo(center.dx + 1.5, center.dy - 0.5)
          ..lineTo(center.dx, center.dy + 5.5)
          ..lineTo(center.dx - 1.5, center.dy - 0.5)
          ..close();
        canvas.drawPath(core, _fillPaint..color = const Color(0xFFF8FAFC));

      case ProjectileKind.sawblade:
        // Genuine spinning 8-tooth serrated fiery sawblade.
        final spinAngle = _age * 8.0;
        final bladeRadius = _hitRadius;
        final teeth = 8;
        canvas.save();
        canvas.translate(center.dx, center.dy);
        // Subtle fiery halo around blade perimeter.
        canvas.drawCircle(
          Offset.zero,
          bladeRadius * 1.18,
          _fillPaint..color = color.withValues(alpha: 0.24),
        );
        canvas.rotate(spinAngle);
        final bladePath = Path();
        final innerR = bladeRadius * 0.68;
        for (var i = 0; i < teeth; i++) {
          final a0 = (2 * math.pi * i) / teeth;
          final aMid = a0 + (math.pi / teeth) * 0.72;
          final ox = math.cos(a0) * bladeRadius;
          final oy = math.sin(a0) * bladeRadius;
          final ix = math.cos(aMid) * innerR;
          final iy = math.sin(aMid) * innerR;
          if (i == 0) {
            bladePath.moveTo(ox, oy);
          } else {
            bladePath.lineTo(ox, oy);
          }
          bladePath.lineTo(ix, iy);
        }
        bladePath.close();
        canvas.drawPath(bladePath, _fillPaint..color = const Color(0xFFFFB703));
        canvas.drawPath(
          bladePath,
          _strokePaint
            ..color = const Color(0xFFFF5E36)
            ..strokeWidth = 1.4,
        );
        canvas.drawCircle(
          Offset.zero,
          bladeRadius * 0.42,
          _fillPaint..color = const Color(0xFF1E293B),
        );
        canvas.drawCircle(
          Offset.zero,
          bladeRadius * 0.20,
          _fillPaint..color = const Color(0xFFFFF3B0),
        );
        canvas.restore();

      case ProjectileKind.missile:
        // Flickering rear rocket exhaust plume (+Y is tail).
        final flicker = 0.75 + 0.25 * math.sin(_age * 52.0);
        final exhaust = Path()
          ..moveTo(center.dx - 2.4, center.dy + 5.5)
          ..lineTo(center.dx, center.dy + 11.5 * flicker)
          ..lineTo(center.dx + 2.4, center.dy + 5.5)
          ..close();
        canvas.drawPath(
          exhaust,
          _fillPaint..color = const Color(0xFFFFD166).withValues(alpha: 0.9),
        );

        // Swept tail stabilizer fins.
        final fins = Path()
          ..moveTo(center.dx, center.dy + 1.0)
          ..lineTo(center.dx - 5.2, center.dy + 6.5)
          ..lineTo(center.dx + 5.2, center.dy + 6.5)
          ..close();
        canvas.drawPath(fins, _fillPaint..color = const Color(0xFFEA580C));

        // Sleek fusiform warhead body & bright nosecone.
        final body = Path()
          ..moveTo(center.dx, center.dy - 8.0)
          ..lineTo(center.dx + 3.0, center.dy - 2.0)
          ..lineTo(center.dx + 2.5, center.dy + 5.5)
          ..lineTo(center.dx - 2.5, center.dy + 5.5)
          ..lineTo(center.dx - 3.0, center.dy - 2.0)
          ..close();
        canvas.drawPath(body, _fillPaint..color = const Color(0xFFFF7B54));
        canvas.drawCircle(
          Offset(center.dx, center.dy - 5.0),
          1.6,
          _fillPaint..color = const Color(0xFFFFF7ED),
        );

      case ProjectileKind.wasp:
        // Bio-mechanical winged micro-drone dart.
        final wingBeat = math.sin(_age * 48.0) * 1.6;
        final lWing = Path()
          ..moveTo(center.dx - 1.0, center.dy - 1.0)
          ..lineTo(center.dx - 7.0, center.dy - 3.0 + wingBeat)
          ..lineTo(center.dx - 4.5, center.dy + 3.5 + wingBeat)
          ..close();
        final rWing = Path()
          ..moveTo(center.dx + 1.0, center.dy - 1.0)
          ..lineTo(center.dx + 7.0, center.dy - 3.0 + wingBeat)
          ..lineTo(center.dx + 4.5, center.dy + 3.5 + wingBeat)
          ..close();
        canvas.drawPath(lWing, _fillPaint..color = const Color(0x88C4B5FD));
        canvas.drawPath(rWing, _fillPaint..color = const Color(0x88C4B5FD));

        final body = Path()
          ..moveTo(center.dx, center.dy - 6.8)
          ..lineTo(center.dx + 2.8, center.dy + 1.5)
          ..lineTo(center.dx, center.dy + 5.5)
          ..lineTo(center.dx - 2.8, center.dy + 1.5)
          ..close();
        canvas.drawPath(body, _fillPaint..color = const Color(0xFF34D399));
        canvas.drawCircle(
          Offset(center.dx, center.dy - 1.5),
          1.8,
          _fillPaint..color = const Color(0xFFE9D5FF),
        );

      case ProjectileKind.miniPayload:
        // Spinning 4-point radiant elemental star-orb.
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate(_age * 7.5);
        canvas.drawCircle(
          Offset.zero,
          5.8,
          _fillPaint..color = color.withValues(alpha: 0.35),
        );
        final star = Path()
          ..moveTo(0, -6.5)
          ..lineTo(2.0, -2.0)
          ..lineTo(6.5, 0)
          ..lineTo(2.0, 2.0)
          ..lineTo(0, 6.5)
          ..lineTo(-2.0, 2.0)
          ..lineTo(-6.5, 0)
          ..lineTo(-2.0, -2.0)
          ..close();
        canvas.drawPath(star, _fillPaint..color = color);
        canvas.drawCircle(
          Offset.zero,
          2.0,
          _fillPaint..color = const Color(0xFFFFFFFF),
        );
        canvas.restore();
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
    _targetEnemy = null;
    _ownerTurret = null;
    _ownerGeneration = null;
    _sourceWeaponId = null;
    _hitCooldownByEnemy.clear();
    _velocity.setZero();
    _prevPosition.setZero();
    _age = 0.0;
    _trailTimer = 0.0;
    super.onRemove();
  }
}

/// Object pool managing reusable [WeaponProjectileComponent] instances.
class ProjectilePool {
  /// Creates a [ProjectilePool] bounded to [maxCapacity] projectiles.
  ProjectilePool({int maxCapacity = 160})
    : _pool = ObjectPool<WeaponProjectileComponent>(
        factory: WeaponProjectileComponent.new,
        maxCapacity: maxCapacity,
      );

  final ObjectPool<WeaponProjectileComponent> _pool;

  /// Current number of idle pooled projectiles.
  int get pooledCount => _pool.pooledCount;

  /// Current number of active checked-out projectiles.
  int get activeCount => _pool.activeCount;

  /// Total projectile instances allocated by this pool.
  int get totalCreated => _pool.totalCreated;

  /// Total calls to [acquire].
  int get totalAcquires => _pool.totalAcquires;

  /// Number of [acquire] calls satisfied without allocation.
  int get poolHits => _pool.poolHits;

  /// Peak concurrent active projectiles observed.
  int get peakActiveCount => _pool.peakActiveCount;

  /// Pool reuse hit rate in `[0.0, 1.0]`.
  double get hitRate => _pool.hitRate;

  /// Acquires an idle [WeaponProjectileComponent] or creates one.
  WeaponProjectileComponent acquire() => _pool.acquire();

  /// Returns [projectile] to the pool.
  void release(WeaponProjectileComponent projectile) =>
      _pool.release(projectile);

  /// Clears all pooled instances.
  void clear() => _pool.clear();
}
