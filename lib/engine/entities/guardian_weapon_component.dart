import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/element_type.dart';
import '../aegis_hive_game.dart';
import '../feedback/feedback_service.dart';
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
  double _recoilOffset = 0.0;
  double _animTime = 0.0;
  int _shotCounter = 0;

  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.6;

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0 || game.isSimulationPaused) {
      return;
    }
    _animTime += dt;
    if (_muzzleFlashTimer > 0) {
      _muzzleFlashTimer = math.max(0.0, _muzzleFlashTimer - dt);
    }
    if (_recoilOffset > 0) {
      _recoilOffset = math.max(0.0, _recoilOffset - 28.0 * dt);
    }

    final fullShieldBoost =
        game.runModifiers.hasFullShieldOverclock &&
            game.runState.shieldRatio >= 0.999
        ? 1.20
        : 1.0;
    _cooldownSeconds = math.max(
      0.0,
      _cooldownSeconds - dt * game.fireRateMultiplier * fullShieldBoost,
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
      _muzzleFlashTimer = 0.09;
      _recoilOffset = 3.5;
    }
  }

  /// Resets weapon cooldown, aim angle, and animation timers for a new run.
  void reset() {
    _cooldownSeconds = 0.0;
    _muzzleFlashTimer = 0.0;
    _recoilOffset = 0.0;
    _animTime = 0.0;
    _shotCounter = 0;
    angle = 0.0;
  }

  void _fireAt(EnemyComponent target) {
    final dir = target.position - position;
    if (dir.length2 <= 1e-6) {
      dir.setValues(0, -1);
    } else {
      dir.normalize();
    }

    _shotCounter++;
    final state = game.runState;
    final mods = game.runModifiers;
    final ammoInfused =
        state.guardianElement != ElementType.kinetic ||
        state.guardianDamageMultiplier >
            mods.baseGuardianDamageMultiplier + 0.05;
    final applyStatus = ammoInfused || mods.hasGuardianCatalyst;
    final critChance = mods.hasGuardianCatalyst ? 0.08 : 0.0;
    final isTwinSalvo = mods.hasGuardianTwinSalvo && (_shotCounter % 5 == 0);
    final perp = Vector2(-dir.y, dir.x);
    final offsets = isTwinSalvo
        ? const <double>[-7.5, 7.5]
        : const <double>[0.0];

    for (final lat in offsets) {
      final spawnPos = position + dir * 18.0 + perp * lat;
      final projectile = GuardianProjectileComponent(
        startPosition: spawnPos,
        velocity: dir * projectileSpeed,
        damage:
            damage *
            state.guardianDamageMultiplier *
            (isTwinSalvo ? 0.80 : 1.0),
        speed: projectileSpeed,
        element: state.guardianElement,
        applyElementStatus: applyStatus,
        critChance: critChance,
        hasSignatureAmmoPerk: ammoInfused,
        canExecuteLowHp: mods.hasGuardianExecute,
        piercesRemaining:
            (ammoInfused && state.guardianElement == ElementType.energy)
            ? 1
            : 0,
        targetEnemy: target,
        ownerGuardian: this,
      );
      game.world.add(projectile);
    }

    game.feedbackService.playSfx(
      GameSfxKind.guardianFire,
      pitchScale: isTwinSalvo
          ? 1.18
          : (state.overdriveUlt.isActive ? 1.12 : 1.0),
      volume: isTwinSalvo ? 0.88 : 0.72,
    );
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final runState = game.runState;
    final elementColor = AegisHiveGame.colorForElement(
      runState.guardianElement,
    );
    final isOverdrive = runState.overdriveUlt.isActive;
    final activeAccent = isOverdrive
        ? Color.lerp(elementColor, const Color(0xFFFFFFFF), 0.35)!
        : elementColor;
    final pulse =
        0.72 + 0.28 * math.sin(_animTime * (isOverdrive ? 14.0 : 5.0));

    canvas.save();
    canvas.translate(center.dx, center.dy);

    // Overdrive aura ring when Overdrive Pulse is active.
    if (isOverdrive) {
      canvas.drawCircle(
        Offset.zero,
        19.5 + 2.0 * pulse,
        _strokePaint
          ..color = const Color(0xFF38BDF8).withValues(alpha: 0.55 * pulse)
          ..strokeWidth = 2.0,
      );
    }

    // Twin recoiling accelerator barrels with glowing elemental rails.
    canvas.save();
    canvas.translate(0.0, _recoilOffset);

    // Stabilizer side winglets on gun carriage.
    final cradle = Path()
      ..moveTo(-14.0, 5.0)
      ..lineTo(-10.5, -10.0)
      ..lineTo(10.5, -10.0)
      ..lineTo(14.0, 5.0)
      ..close();
    canvas.drawPath(cradle, _fillPaint..color = const Color(0xFF0E2144));
    canvas.drawPath(
      cradle,
      _strokePaint
        ..color = const Color(0xFF4F86C6)
        ..strokeWidth = 1.4,
    );

    for (final side in const <double>[-1.0, 1.0]) {
      final bx = side * 5.8;
      // Armored barrel sleeve.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(bx, -13.0), width: 5.0, height: 18.0),
          const Radius.circular(1.8),
        ),
        _fillPaint..color = const Color(0xFF94B8E8),
      );
      // Glowing elemental rail strip inside barrel.
      canvas.drawLine(
        Offset(bx, -5.0),
        Offset(bx, -21.0),
        _strokePaint
          ..color = activeAccent
          ..strokeWidth = 1.6,
      );

      // Crisp twin muzzle flash cones when firing.
      if (_muzzleFlashTimer > 0) {
        final f = (_muzzleFlashTimer / 0.09).clamp(0.0, 1.0);
        final flash = Path()
          ..moveTo(bx - 3.6, -22.0)
          ..lineTo(bx, -22.0 - 9.0 * f)
          ..lineTo(bx + 3.6, -22.0)
          ..close();
        canvas.drawPath(
          flash,
          _fillPaint..color = activeAccent.withValues(alpha: 0.75 * f),
        );
        canvas.drawCircle(
          Offset(bx, -22.5),
          2.6 * f,
          _fillPaint..color = Color.fromRGBO(255, 255, 255, f),
        );
      }
    }
    canvas.restore();

    // Central armored octagonal Command Core chassis.
    final chassis = Path();
    for (var i = 0; i < 8; i++) {
      final theta = i * (math.pi / 4) + (math.pi / 8);
      final px = math.cos(theta) * 13.5;
      final py = math.sin(theta) * 13.5;
      if (i == 0) {
        chassis.moveTo(px, py);
      } else {
        chassis.lineTo(px, py);
      }
    }
    chassis.close();
    canvas.drawPath(chassis, _fillPaint..color = const Color(0xFF0B1730));
    canvas.drawPath(
      chassis,
      _strokePaint
        ..color = activeAccent
        ..strokeWidth = 1.8,
    );

    // Glowing central elemental reactor orb.
    canvas.drawCircle(
      Offset.zero,
      7.2,
      _fillPaint..color = activeAccent.withValues(alpha: 0.35 * pulse),
    );
    canvas.drawCircle(Offset.zero, 4.6, _fillPaint..color = activeAccent);
    canvas.drawCircle(
      Offset.zero,
      2.1,
      _fillPaint..color = const Color(0xFFFFFFFF),
    );

    canvas.restore();
  }
}
