import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/combat/element_type.dart';
import '../../domain/combat/hit_event.dart';
import '../../domain/combat/run_state.dart';
import '../../domain/combat/status_effect.dart';
import '../../domain/weapons/weapon_id.dart';
import '../aegis_hive_game.dart';
import '../entities/enemy_component.dart';
import 'beam_vfx_component.dart';

/// Persistent arena hazard zones spawned by shotguns, thermal weapons,
/// and gravity wells.
enum HazardZoneKind { shrapnelMine, napalmZone, gravityWell }

/// Procedural battlefield hazard zone interacting with nearby enemies.
class HazardZoneComponent extends PositionComponent
    with HasGameReference<AegisHiveGame> {
  /// Creates a [HazardZoneComponent] centered at [center].
  HazardZoneComponent({
    required this.kind,
    required Vector2 center,
    required this.element,
    required this.sourceWeaponId,
    required this.radius,
    required this.damage,
    required this.durationSeconds,
    this.tickIntervalSeconds = 0.40,
    this.statusDurationSeconds = 3.0,
    this.statusPotency = 8.0,
    this.pullStrength = 100.0,
    this.recursionDepth = 0,
  }) : super(
         position: center,
         size: Vector2.all(radius * 2),
         anchor: Anchor.center,
         priority: 4,
       );

  /// Behavioral archetype of this hazard zone.
  final HazardZoneKind kind;

  /// Elemental family of damage emitted by this zone.
  final ElementType element;

  /// Originating weapon identifier.
  final WeaponId? sourceWeaponId;

  /// Effective zone radius in logical units.
  final double radius;

  /// Damage applied per pulse or mine detonation.
  final double damage;

  /// Total zone lifetime in seconds.
  final double durationSeconds;

  /// Seconds between periodic damage ticks for napalm/gravity zones.
  final double tickIntervalSeconds;

  /// Duration of applied elemental status tag.
  final double statusDurationSeconds;

  /// Potency of applied elemental status tag.
  final double statusPotency;

  /// Inward pull velocity strength for [HazardZoneKind.gravityWell].
  final double pullStrength;

  /// Fusion recursion depth propagated to [DamageRequest]s.
  final int recursionDepth;

  double _age = 0.0;
  double _tickCooldown = 0.0;
  bool _detonated = false;

  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;

  @override
  void update(double dt) {
    super.update(dt);
    if (game.runState.status != RunStatus.active) {
      return;
    }

    _age += dt;
    if (_age >= durationSeconds) {
      if (kind == HazardZoneKind.shrapnelMine && !_detonated) {
        _detonateMine();
      } else {
        removeFromParent();
      }
      return;
    }

    switch (kind) {
      case HazardZoneKind.shrapnelMine:
        if (_age >= 0.10 && !_detonated) {
          final triggerDistSq = math.pow(radius * 0.55, 2);
          for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
            if (!enemy.isMounted || enemy.isDead) {
              continue;
            }
            if (enemy.position.distanceToSquared(position) <= triggerDistSq) {
              _detonateMine();
              return;
            }
          }
        }
      case HazardZoneKind.napalmZone:
        _tickCooldown -= dt;
        if (_tickCooldown <= 0) {
          _tickCooldown = tickIntervalSeconds;
          _pulseAreaDamage(defaultStatusTagFor(ElementType.thermal));
        }
      case HazardZoneKind.gravityWell:
        game.revealCloakedEnemiesNear(position, radius * 1.35);
        final pullRadiusSq = math.pow(radius * 1.35, 2);
        for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
          if (!enemy.isMounted || enemy.isDead) {
            continue;
          }
          if (enemy.position.distanceToSquared(position) <= pullRadiusSq) {
            enemy.applyPullTowards(position, pullStrength, dt);
          }
        }
        _tickCooldown -= dt;
        if (_tickCooldown <= 0) {
          _tickCooldown = tickIntervalSeconds;
          _pulseAreaDamage(StatusTag.pulled);
        }
    }
  }

  void _detonateMine() {
    _detonated = true;
    _pulseAreaDamage(StatusTag.fractured);
    game.world.add(
      ShockwaveRingComponent(
        center: position.clone(),
        color: const Color(0xFF93C5FD),
        startRadius: 8.0,
        endRadius: radius,
        durationSeconds: 0.24,
      ),
    );
    game.particlePool.spawnBurst(
      game.world,
      origin: position,
      color: const Color(0xFF93C5FD),
      count: 6,
    );
    removeFromParent();
  }

  void _pulseAreaDamage(StatusTag tag) {
    final radiusSq = radius * radius;
    for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      final combined = radius + enemy.stats.radius;
      if (enemy.position.distanceToSquared(position) <=
          math.max(radiusSq, combined * combined * 0.65)) {
        enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: damage,
            element: element,
            sourceWeaponId: sourceWeaponId,
            appliedStatusTag: tag,
            statusDurationSeconds: statusDurationSeconds,
            statusPotency: statusPotency,
            recursionDepth: recursionDepth,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
      }
    }
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final lifeRatio = (1.0 - _age / durationSeconds).clamp(0.15, 1.0);

    switch (kind) {
      case HazardZoneKind.shrapnelMine:
        final pulse = 0.7 + 0.3 * math.sin(_age * 10.0);
        _fillPaint.color = const Color(0xFF60A5FA).withValues(alpha: 0.35);
        _strokePaint.color = const Color(0xFFBFDBFE).withValues(alpha: pulse);
        canvas.drawCircle(center, 10.0, _fillPaint);
        canvas.drawCircle(center, 10.0, _strokePaint);
        canvas.drawCircle(
          center,
          3.5,
          _fillPaint..color = const Color(0xFFEF4444),
        );
      case HazardZoneKind.napalmZone:
        _fillPaint.color = const Color(0xFFFB923C)
            .withValues(alpha: 0.22 * lifeRatio);
        _strokePaint.color = const Color(0xFFF97316)
            .withValues(alpha: 0.65 * lifeRatio);
        canvas.drawCircle(center, radius, _fillPaint);
        canvas.drawCircle(center, radius, _strokePaint);
      case HazardZoneKind.gravityWell:
        _fillPaint.color = const Color(0xFF7C3AED)
            .withValues(alpha: 0.20 * lifeRatio);
        _strokePaint.color = const Color(0xFFC084FC)
            .withValues(alpha: 0.72 * lifeRatio);
        canvas.drawCircle(center, radius, _fillPaint);
        canvas.drawCircle(center, radius, _strokePaint);
        canvas.drawCircle(
          center,
          radius * 0.45,
          _strokePaint..color = const Color(0xFFE9D5FF).withValues(alpha: 0.8),
        );
        canvas.drawCircle(
          center,
          7.0,
          _fillPaint..color = const Color(0xFF090514),
        );
    }
  }
}
