import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/combat/element_type.dart';
import '../../domain/combat/hit_event.dart';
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
       ) {
    final c = Offset(radius, radius);
    _cachedZoneRect = Rect.fromCircle(center: c, radius: radius);
    _cachedOuterArcRect = Rect.fromCircle(center: c, radius: radius * 0.72);
    _cachedInnerArcRect = Rect.fromCircle(center: c, radius: radius * 0.42);
    _cachedZoneShader = switch (kind) {
      HazardZoneKind.napalmZone => const RadialGradient(
        colors: <Color>[
          Color.fromRGBO(255, 160, 64, 0.28),
          Color.fromRGBO(249, 115, 22, 0.14),
          Color.fromRGBO(249, 115, 22, 0.0),
        ],
        stops: <double>[0.0, 0.55, 1.0],
      ).createShader(_cachedZoneRect),
      HazardZoneKind.gravityWell => const RadialGradient(
        colors: <Color>[
          Color.fromRGBO(124, 58, 237, 0.34),
          Color.fromRGBO(167, 139, 250, 0.14),
          Color.fromRGBO(124, 58, 237, 0.0),
        ],
        stops: <double>[0.0, 0.58, 1.0],
      ).createShader(_cachedZoneRect),
      HazardZoneKind.shrapnelMine => null,
    };
  }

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

  late final Rect _cachedZoneRect;
  late final Rect _cachedOuterArcRect;
  late final Rect _cachedInnerArcRect;
  late final Shader? _cachedZoneShader;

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
    if (dt <= 0 || game.isSimulationPaused || _detonated) {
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
    final fadeOut = (durationSeconds - _age).clamp(0.0, 0.45) / 0.45;
    final fadeIn = (_age / 0.14).clamp(0.0, 1.0);
    final lifeAlpha = (fadeIn * fadeOut).clamp(0.0, 1.0);
    final seed = (position.x * 0.13 + position.y * 0.29);

    switch (kind) {
      case HazardZoneKind.shrapnelMine:
        final pulse = 0.65 + 0.35 * math.sin(_age * 11.0);
        // Subtle dashed trigger envelope.
        _strokePaint
          ..color = const Color(0xFF60A5FA).withValues(alpha: 0.22 * lifeAlpha)
          ..strokeWidth = 1.0;
        for (var i = 0; i < 6; i++) {
          final theta = i * (math.pi / 3) + _age * 0.7;
          canvas.drawArc(
            Rect.fromCircle(center: center, radius: radius * 0.48),
            theta,
            0.35,
            false,
            _strokePaint,
          );
        }
        // 6 protruding mine spikes.
        _strokePaint
          ..color = const Color(0xFFBFDBFE).withValues(alpha: 0.90 * lifeAlpha)
          ..strokeWidth = 1.6;
        for (var i = 0; i < 6; i++) {
          final theta = i * (math.pi / 3) + _age * 0.9;
          canvas.drawLine(
            Offset(
              center.dx + math.cos(theta) * 6.5,
              center.dy + math.sin(theta) * 6.5,
            ),
            Offset(
              center.dx + math.cos(theta) * 11.5,
              center.dy + math.sin(theta) * 11.5,
            ),
            _strokePaint,
          );
        }
        // Metallic hexagonal casing + pulsing armed red beacon core.
        final hex = Path();
        for (var i = 0; i < 6; i++) {
          final theta = i * (math.pi / 3) + _age * 0.9;
          final p = Offset(
            center.dx + math.cos(theta) * 7.8,
            center.dy + math.sin(theta) * 7.8,
          );
          if (i == 0) {
            hex.moveTo(p.dx, p.dy);
          } else {
            hex.lineTo(p.dx, p.dy);
          }
        }
        hex.close();
        canvas.drawPath(
          hex,
          _fillPaint
            ..shader = null
            ..color = const Color(0xFF1E3A5F)
                .withValues(alpha: 0.92 * lifeAlpha),
        );
        canvas.drawPath(hex, _strokePaint..strokeWidth = 1.2);
        canvas.drawCircle(
          center,
          3.2,
          _fillPaint
            ..shader = null
            ..color = const Color(0xFFEF4444)
                .withValues(alpha: pulse * lifeAlpha),
        );

      case HazardZoneKind.napalmZone:
        // Soft atmospheric radial plasma ember pool (cached shader).
        canvas.drawCircle(
          center,
          radius,
          _fillPaint
            ..shader = _cachedZoneShader
            ..color = Color.fromRGBO(255, 255, 255, lifeAlpha),
        );
        _fillPaint.shader = null;

        // Animated shimmering embers & rising sparks inside the molten pool.
        for (var i = 0; i < 6; i++) {
          final theta =
              seed + i * (math.pi / 3) + _age * (i.isEven ? 0.6 : -0.5);
          final radialT = ((_age * 0.75 + i * 0.19) % 1.0);
          final dist = radius * (0.22 + 0.62 * radialT);
          final sparkAlpha =
              (1.0 - radialT) *
              (0.65 + 0.35 * math.sin(_age * 12.0 + i)) *
              lifeAlpha;
          final px = center.dx + math.cos(theta) * dist;
          final py = center.dy + math.sin(theta) * dist - radialT * 5.0;
          canvas.drawCircle(
            Offset(px, py),
            1.6 + (1.0 - radialT) * 1.4,
            _fillPaint
              ..color =
                  (i.isEven ? const Color(0xFFFFD166) : const Color(0xFFFF6B35))
                      .withValues(alpha: sparkAlpha),
          );
        }

      case HazardZoneKind.gravityWell:
        // Cosmic gravitational lensing gradient (cached shader) + spiral arcs.
        canvas.drawCircle(
          center,
          radius,
          _fillPaint
            ..shader = _cachedZoneShader
            ..color = Color.fromRGBO(255, 255, 255, lifeAlpha),
        );
        _fillPaint.shader = null;

        // 3 Rotating curved spiral accretion arcs drawing inward.
        _strokePaint.strokeCap = StrokeCap.round;
        for (var i = 0; i < 3; i++) {
          final baseAngle = _age * 3.8 + i * (2 * math.pi / 3);
          _strokePaint
            ..color = const Color(0xFFC084FC)
                .withValues(alpha: 0.68 * lifeAlpha)
            ..strokeWidth = 1.6;
          canvas.drawArc(
            _cachedOuterArcRect,
            baseAngle,
            1.25,
            false,
            _strokePaint,
          );
          _strokePaint
            ..color = const Color(0xFFE9D5FF)
                .withValues(alpha: 0.78 * lifeAlpha)
            ..strokeWidth = 1.2;
          canvas.drawArc(
            _cachedInnerArcRect,
            baseAngle + 0.55,
            1.35,
            false,
            _strokePaint,
          );
        }

        // 6 Inward-spiraling cosmic dust motes.
        for (var i = 0; i < 6; i++) {
          final progress = (_age * 0.9 + i * 0.17) % 1.0;
          final dist = radius * 0.92 * (1.0 - progress);
          final theta = _age * 5.2 + i * (math.pi / 3) + progress * 2.2;
          final px = center.dx + math.cos(theta) * dist;
          final py = center.dy + math.sin(theta) * dist;
          canvas.drawCircle(
            Offset(px, py),
            1.6,
            _fillPaint
              ..color = const Color(0xFFEDE9FE)
                  .withValues(alpha: (1.0 - progress) * 0.85 * lifeAlpha),
          );
        }

        // Deep singularity event-horizon orb & violet photon ring.
        canvas.drawCircle(
          center,
          7.5,
          _fillPaint
            ..color = const Color(0xFF060212).withValues(alpha: lifeAlpha),
        );
        canvas.drawCircle(
          center,
          7.5,
          _strokePaint
            ..color = const Color(0xFFE9D5FF).withValues(alpha: 0.9 * lifeAlpha)
            ..strokeWidth = 1.4,
        );
    }
  }
}
