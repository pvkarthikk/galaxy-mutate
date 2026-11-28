import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/element_type.dart';
import '../aegis_hive_game.dart';
import 'enemy_component.dart';
import 'guardian_projectile_component.dart';

/// Central Fortress Guardian turret auto-targeting and firing at incoming enemies.
class GuardianWeaponComponent extends PositionComponent
    with HasGameReference<AegisHiveGame> {
  /// Creates the central [GuardianWeaponComponent] at the Fortress Dome hub.
  GuardianWeaponComponent({
    this.fireIntervalSeconds = 1.0 / 4.2,
    this.damage = 18.0,
    this.projectileSpeed = 560.0,
    this.element = ElementType.kinetic,
  }) : super(
         position: Vector2(ArenaConstants.guardianX, ArenaConstants.guardianY),
         size: Vector2.all(48.0),
         anchor: Anchor.center,
         priority: 20,
       );

  /// Delay in seconds between Guardian shots.
  final double fireIntervalSeconds;

  /// Base damage dealt by each Guardian round.
  final double damage;

  /// Projectile travel speed in logical units per second.
  final double projectileSpeed;

  /// Current elemental affinity of Guardian shots.
  final ElementType element;

  double _cooldownSeconds = 0.0;
  double _muzzleFlashTimer = 0.0;

  final Paint _bodyPaint = Paint()..color = const Color(0xFF173B66);
  final Paint _outlinePaint = Paint()
    ..color = const Color(0xFF7CE8FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;
  final Paint _barrelPaint = Paint()..color = const Color(0xFFBFEFFF);
  final Paint _muzzlePaint = Paint()..color = const Color(0xFF38BDF8);

  @override
  void update(double dt) {
    super.update(dt);
    if (_muzzleFlashTimer > 0) {
      _muzzleFlashTimer = math.max(0.0, _muzzleFlashTimer - dt);
    }

    if (game.isSimulationPaused) {
      return;
    }

    _cooldownSeconds = math.max(
      0.0,
      _cooldownSeconds - dt * game.fireRateMultiplier,
    );

    final target = game.selectCurrentTarget();
    if (target == null) {
      return;
    }

    final toTarget = target.position - position;
    if (toTarget.length2 > 1e-6) {
      angle = math.atan2(toTarget.y, toTarget.x) + math.pi / 2;
    }

    if (_cooldownSeconds <= 0) {
      _cooldownSeconds = fireIntervalSeconds;
      _fireAt(target);
      _muzzleFlashTimer = 0.06;
    }
  }

  void _fireAt(EnemyComponent target) {
    final dir = target.position - position;
    if (dir.length2 <= 1e-6) {
      dir.setValues(0, -1);
    } else {
      dir.normalize();
    }

    final state = game.runState;
    final applyStatus =
        state.guardianElement != ElementType.kinetic ||
        state.guardianDamageMultiplier > 1.0;
    final spawnPos = position + dir * 18.0;
    final projectile = GuardianProjectileComponent(
      startPosition: spawnPos,
      velocity: dir * projectileSpeed,
      damage: damage * state.guardianDamageMultiplier,
      speed: projectileSpeed,
      element: state.guardianElement,
      applyElementStatus: applyStatus,
      targetEnemy: target,
    );
    game.world.add(projectile);
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);

    // Twin barrels pointing upward in local space (rotated via component angle).
    canvas.drawRect(
      Rect.fromLTWH(center.dx - 7.0, center.dy - 21.0, 4.0, 14.0),
      _barrelPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(center.dx + 3.0, center.dy - 21.0, 4.0, 14.0),
      _barrelPaint,
    );

    if (_muzzleFlashTimer > 0) {
      canvas.drawCircle(Offset(center.dx, center.dy - 22.0), 5.5, _muzzlePaint);
    }

    canvas.drawCircle(center, 12.0, _bodyPaint);
    canvas.drawCircle(center, 12.0, _outlinePaint);
  }
}
