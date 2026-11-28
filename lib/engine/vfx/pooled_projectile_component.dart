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
  }) {
    _pool = pool;
    _released = false;
    _kind = kind;
    _element = element;
    _sourceWeaponId = sourceWeaponId;
    _statusTag = statusTag;
    position.setFrom(startPosition);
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
    _hitCooldownByEnemy.clear();

    final dim = math.max(hitRadius * 2.4, 12.0);
    size.setValues(dim, dim);
    angle = math.atan2(_velocity.y, _velocity.x) + math.pi / 2;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (game.runState.status != RunStatus.active) {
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
      if (enemy.position.distanceToSquared(position) <= combined * combined) {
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
        _fillPaint.color = const Color(0xFFE2E8F0);
        canvas.drawCircle(center, 3.4, _fillPaint);
      case ProjectileKind.sawblade:
        _fillPaint.color = color.withValues(alpha: 0.35);
        _strokePaint.color = const Color(0xFFFFB703);
        canvas.drawCircle(center, _hitRadius, _fillPaint);
        canvas.drawCircle(center, _hitRadius, _strokePaint);
        for (var i = 0; i < 4; i++) {
          final theta = i * math.pi / 2;
          canvas.drawLine(
            Offset(
              center.dx - math.cos(theta) * _hitRadius,
              center.dy - math.sin(theta) * _hitRadius,
            ),
            Offset(
              center.dx + math.cos(theta) * _hitRadius,
              center.dy + math.sin(theta) * _hitRadius,
            ),
            _strokePaint,
          );
        }
      case ProjectileKind.missile:
        _fillPaint.color = const Color(0xFFFF7B54);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: 6.0, height: 14.0),
            const Radius.circular(3.0),
          ),
          _fillPaint,
        );
      case ProjectileKind.wasp:
        _fillPaint.color = const Color(0xFF34D399);
        final path = Path()
          ..moveTo(center.dx, center.dy - 6.0)
          ..lineTo(center.dx - 5.0, center.dy + 5.0)
          ..lineTo(center.dx + 5.0, center.dy + 5.0)
          ..close();
        canvas.drawPath(path, _fillPaint);
      case ProjectileKind.miniPayload:
        _fillPaint.color = color;
        _strokePaint.color = const Color(0xFFFFFFFF);
        canvas.drawCircle(center, 4.5, _fillPaint);
        canvas.drawCircle(center, 4.5, _strokePaint);
    }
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

  /// Acquires an idle [WeaponProjectileComponent] or creates one.
  WeaponProjectileComponent acquire() => _pool.acquire();

  /// Returns [projectile] to the pool.
  void release(WeaponProjectileComponent projectile) =>
      _pool.release(projectile);

  /// Clears all pooled instances.
  void clear() => _pool.clear();
}
