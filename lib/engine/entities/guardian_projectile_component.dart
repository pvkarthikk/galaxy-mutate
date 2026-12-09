import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/element_type.dart';
import '../../domain/combat/hit_event.dart';
import '../../domain/combat/run_state.dart';
import '../aegis_hive_game.dart';
import '../vfx/beam_vfx_component.dart';
import '../vfx/pooled_projectile_component.dart';
import '../../domain/combat/status_effect.dart';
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
    this.critChance = 0.0,
    this.hasSignatureAmmoPerk = false,
    this.canExecuteLowHp = false,
    this.piercesRemaining = 0,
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

  /// Bonus critical strike probability from Guardian Core Lv.6 Catalyst.
  final double critChance;

  /// Whether signature elemental Guardian Ammo perk activates on hit.
  final bool hasSignatureAmmoPerk;

  /// Whether Guardian Core Lv.10 Apex Execute finishes non-bosses < 15% HP.
  final bool canExecuteLowHp;

  /// Remaining enemies this projectile can pierce (Energy Signature Ammo).
  int piercesRemaining;

  /// Collision radius in logical units.
  final double hitRadius;

  EnemyComponent? _targetEnemy;
  GuardianWeaponComponent? _ownerGuardian;
  final Vector2 _prevPosition;
  final Set<String> _hitEnemyIds = <String>{};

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
    if (_hitEnemyIds.isEmpty &&
        locked != null &&
        locked.isMounted &&
        !locked.isDead) {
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
      if (!enemy.isMounted ||
          enemy.isDead ||
          _hitEnemyIds.contains(enemy.enemyId)) {
        continue;
      }
      final combinedRadius = hitRadius + enemy.stats.radius;
      if (_distancePointToSegmentSquared(
            enemy.position,
            _prevPosition,
            position,
          ) <=
          combinedRadius * combinedRadius) {
        _hitEnemyIds.add(enemy.enemyId);
        final hit = enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: damage,
            element: element,
            critChance: critChance,
            critMultiplier: 1.65,
            applyElementStatus: applyElementStatus,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );

        // Guardian Core Lv.10: Apex Execute non-bosses below 15% HP.
        if (canExecuteLowHp &&
            !enemy.isDead &&
            !enemy.stats.isBoss &&
            enemy.maxHp > 0 &&
            (enemy.currentHp / enemy.maxHp) <= 0.15) {
          enemy.applyRawDamage(enemy.currentHp + 1.0);
          game.world.add(
            ShockwaveRingComponent(
              center: enemy.position.clone(),
              color: const Color(0xFFFFD166),
              startRadius: 6.0,
              endRadius: 34.0,
              durationSeconds: 0.22,
            ),
          );
        }

        if (hasSignatureAmmoPerk) {
          _triggerSignatureElementPerk(
            enemy,
            killed: hit.isKill || enemy.isDead,
          );
        }

        if (piercesRemaining > 0) {
          piercesRemaining--;
          _targetEnemy = null;
          continue;
        }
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

  void _triggerSignatureElementPerk(
    EnemyComponent primary, {
    required bool killed,
  }) {
    final origin = primary.position.clone();
    switch (element) {
      case ElementType.kinetic:
        if (!primary.isDead) {
          primary.applyKnockback(14.0);
        }
      case ElementType.thermal:
        game.world.add(
          ShockwaveRingComponent(
            center: origin,
            color: const Color(0xFFFF7B54),
            startRadius: 6.0,
            endRadius: 42.0,
            durationSeconds: 0.20,
            strokeWidth: 2.0,
          ),
        );
        const splashRadiusSq = 42.0 * 42.0;
        for (final other in List<EnemyComponent>.of(game.activeEnemies)) {
          if (!other.isMounted ||
              other.isDead ||
              other.enemyId == primary.enemyId) {
            continue;
          }
          if (other.position.distanceToSquared(origin) <= splashRadiusSq) {
            other.applyHit(
              DamageRequest(
                targetEnemyId: other.enemyId,
                baseDamage: damage * 0.45,
                element: ElementType.thermal,
                applyElementStatus: true,
                statusDurationSeconds: 2.5,
                statusPotency: 7.0,
                isReactionDamage: true,
                targetX: other.position.x,
                targetY: other.position.y,
              ),
            );
          }
        }
      case ElementType.electric:
        EnemyComponent? nearest;
        var bestDistSq = 115.0 * 115.0;
        for (final other in game.activeEnemies) {
          if (!other.isMounted ||
              other.isDead ||
              other.enemyId == primary.enemyId) {
            continue;
          }
          final d2 = other.position.distanceToSquared(origin);
          if (d2 <= bestDistSq) {
            bestDistSq = d2;
            nearest = other;
          }
        }
        if (nearest != null) {
          game.world.add(
            BeamPolylineVfxComponent(
              points: <Vector2>[origin, nearest.position.clone()],
              color: const Color(0xFF38BDF8),
              strokeWidth: 2.2,
              durationSeconds: 0.14,
              jagged: true,
            ),
          );
          nearest.applyHit(
            DamageRequest(
              targetEnemyId: nearest.enemyId,
              baseDamage: damage * 0.50,
              element: ElementType.electric,
              applyElementStatus: true,
              statusDurationSeconds: 2.5,
              isReactionDamage: true,
              targetX: nearest.position.x,
              targetY: nearest.position.y,
            ),
          );
        }
      case ElementType.energy:
        // Handled natively via _piercesRemaining = 1.
        break;
      case ElementType.swarmControl:
        if (killed && game.canSpawnPooledProjectile) {
          final wasp = game.projectilePool.acquire()
            ..configure(
              pool: game.projectilePool,
              kind: ProjectileKind.wasp,
              element: ElementType.swarmControl,
              sourceWeaponId: null,
              statusTag: StatusTag.pulled,
              startPosition: origin,
              velocity: Vector2(0, -270.0),
              speed: 270.0,
              damage: damage * 0.65,
              critChance: 0.10,
              critMultiplier: 1.5,
              statusDuration: 2.0,
              statusPotency: 1.0,
              hitRadius: 5.0,
              canSplit: false,
              lifetimeSeconds: 2.4,
            );
          game.world.add(wasp);
        }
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
