import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/element_type.dart';
import '../../domain/combat/hit_event.dart';
import '../aegis_hive_game.dart';
import 'enemy_component.dart';

/// Auto-fired Guardian energy round traveling toward an enemy target.
class GuardianProjectileComponent extends PositionComponent
    with HasGameReference<AegisHiveGame> {
  /// Creates a Guardian projectile at [startPosition] with initial [velocity].
  GuardianProjectileComponent({
    required Vector2 startPosition,
    required this.velocity,
    required this.damage,
    required this.speed,
    this.element = ElementType.kinetic,
    this.applyElementStatus = false,
    this.targetEnemy,
    this.hitRadius = 6.0,
  }) : super(
         position: startPosition,
         size: Vector2(6.0, 16.0),
         anchor: Anchor.center,
         priority: 15,
       ) {
    angle = math.atan2(velocity.y, velocity.x) + math.pi / 2;
  }

  /// Current velocity vector in logical units per second.
  final Vector2 velocity;

  /// Damage applied on impact.
  final double damage;

  /// Linear speed used when tracking [targetEnemy].
  final double speed;

  /// Elemental tag carried by this round.
  final ElementType element;

  /// Whether this round inflicts its elemental status tag on hit.
  final bool applyElementStatus;

  /// Optional locked enemy for slight tracking correction.
  final EnemyComponent? targetEnemy;

  /// Collision radius in logical units.
  final double hitRadius;

  final Paint _glowPaint = Paint()
    ..color = const Color(0x8838BDF8)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

  final Paint _corePaint = Paint()..color = const Color(0xFFE0F7FF);

  @override
  void update(double dt) {
    super.update(dt);
    if (game.isSimulationPaused) {
      return;
    }

    final locked = targetEnemy;
    if (locked != null && locked.isMounted && !locked.isDead) {
      final toEnemy = locked.position - position;
      if (toEnemy.length2 > 1e-6) {
        velocity
          ..setFrom(toEnemy)
          ..normalize()
          ..scale(speed);
        angle = math.atan2(velocity.y, velocity.x) + math.pi / 2;
      }
    }

    position.addScaled(velocity, dt);

    for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      final combinedRadius = hitRadius + enemy.stats.radius;
      if (enemy.position.distanceToSquared(position) <=
          combinedRadius * combinedRadius) {
        enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: damage,
            element: element,
            applyElementStatus: applyElementStatus,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
        removeFromParent();
        return;
      }
    }

    if (position.x < -24 ||
        position.x > ArenaConstants.worldWidth + 24 ||
        position.y < -36 ||
        position.y > ArenaConstants.worldHeight + 24) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final glowRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.x, size.y),
      const Radius.circular(3.0),
    );
    canvas.drawRRect(glowRect, _glowPaint);

    final coreRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(1.5, 2.0, size.x - 3.0, size.y - 4.0),
      const Radius.circular(2.0),
    );
    canvas.drawRRect(coreRect, _corePaint);
  }
}
