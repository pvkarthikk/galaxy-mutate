import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/element_type.dart';
import '../../domain/combat/hit_event.dart';
import '../../domain/combat/run_state.dart';
import '../aegis_hive_game.dart';
import 'enemy_component.dart';
import 'guardian_weapon_component.dart';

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
    this._targetEnemy,
    this.hitRadius = 6.0,
    this._ownerGuardian,
  }) : _prevPosition = startPosition.clone(),
       super(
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

  /// Collision radius in logical units.
  final double hitRadius;

  EnemyComponent? _targetEnemy;
  GuardianWeaponComponent? _ownerGuardian;
  final Vector2 _prevPosition;

  /// Optional locked enemy for slight tracking correction.
  EnemyComponent? get targetEnemy => _targetEnemy;

  final Paint _glowPaint = Paint()..style = PaintingStyle.fill;
  final Paint _corePaint = Paint()..color = const Color(0xFFFFFFFF);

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

    final owner = _ownerGuardian;
    if (owner != null && (!owner.isMounted || owner.isRemoving)) {
      removeFromParent();
      return;
    }

    final locked = _targetEnemy;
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

    _prevPosition.setFrom(position);
    position.addScaled(velocity, dt);

    for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
      if (!enemy.isMounted || enemy.isDead) {
        continue;
      }
      final combinedRadius = hitRadius + enemy.stats.radius;
      if (_distancePointToSegmentSquared(
            enemy.position,
            _prevPosition,
            position,
          ) <=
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

  @override
  void render(Canvas canvas) {
    final accent = AegisHiveGame.colorForElement(element);
    final cx = size.x / 2;

    // Tapered glowing elemental plasma lance.
    final outer = Path()
      ..moveTo(cx, 0.0)
      ..lineTo(cx + 3.4, size.y * 0.48)
      ..lineTo(cx, size.y)
      ..lineTo(cx - 3.4, size.y * 0.48)
      ..close();
    canvas.drawPath(outer, _glowPaint..color = accent.withValues(alpha: 0.55));

    final inner = Path()
      ..moveTo(cx, 1.5)
      ..lineTo(cx + 1.6, size.y * 0.46)
      ..lineTo(cx, size.y * 0.88)
      ..lineTo(cx - 1.6, size.y * 0.46)
      ..close();
    canvas.drawPath(inner, _corePaint);
  }

  @override
  void onRemove() {
    _targetEnemy = null;
    _ownerGuardian = null;
    super.onRemove();
  }
}
