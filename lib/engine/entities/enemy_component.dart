import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/enemy_archetype.dart';
import '../../domain/combat/hit_event.dart';
import '../../domain/combat/status_effect.dart';
import '../../domain/combat/target_selector.dart';
import '../../domain/hive/mutations.dart';
import '../aegis_hive_game.dart';
import '../vfx/beam_vfx_component.dart';

/// Base procedural enemy entity moving down the 9:16 battlefield toward the dome.
class EnemyComponent extends PositionComponent
    with HasGameReference<AegisHiveGame>, TapCallbacks {
  /// Creates an [EnemyComponent] configured with [stats] and scaled [maxHp].
  EnemyComponent({
    required this.enemyId,
    required this.stats,
    required this.maxHp,
    required Vector2 startPosition,
    this.damageMultiplier = 1.0,
    this.isMutated = false,
    this.behavioralMutation,
  }) : currentHp = maxHp,
       _baseX = startPosition.x,
       super(
         position: startPosition,
         size: Vector2.all(math.max(stats.radius * 2.4, 44.0)),
         anchor: Anchor.center,
         priority: 10,
       ) {
    if (behavioralMutation == BehavioralMutationId.cloakedStalkers) {
      isTargetable = false;
    }
    _fillPaint.color = _fillColorFor(stats.archetype);
    _strokePaint.color = _strokeColorFor(stats.archetype);
  }

  /// Unique runtime ID used by targeting and Force Focus.
  final String enemyId;

  /// Archetype combat parameters.
  final EnemyArchetypeStats stats;

  /// Maximum HP for this spawned enemy.
  final double maxHp;

  /// Stage dome-damage scaling multiplier.
  final double damageMultiplier;

  /// Current remaining HP.
  double currentHp;

  /// Scaled dome damage inflicted on contact with the Fortress Dome.
  double get scaledDomeDamage => stats.domeDamage * damageMultiplier;

  /// Whether this enemy holds any explicit mutation flag.
  final bool isMutated;

  /// Optional Axis-2 Behavioral Mutation active on this enemy.
  final BehavioralMutationId? behavioralMutation;

  /// Whether weapons are allowed to target this enemy.
  bool isTargetable = true;

  /// Active elemental status tags attached to this enemy.
  final EnemyStatusContainer statuses = EnemyStatusContainer();

  double _baseX;
  double _ageSeconds = 0.0;
  double _hitFlashTimer = 0.0;
  double _behaviorTimer = 0.0;
  double _nextEmpTriggerSeconds = 0.8;
  double _nextAcidShotSeconds = 0.5;
  bool _hasBlinked = false;
  bool _hasTerminated = false;

  /// Whether this enemy has already died or impacted the dome.
  bool get isDead => currentHp <= 0 || _hasTerminated;

  /// Whether this enemy is currently hidden in stealth.
  bool get isCloaked => !isTargetable;

  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  final Paint _flashPaint = Paint()..color = const Color(0xFFFFFFFF);
  final Paint _hpBgPaint = Paint()..color = const Color(0xAA0B1325);
  final Paint _hpFillPaint = Paint()..color = const Color(0xFF4ADE80);
  final Paint _focusPaint = Paint()
    ..color = const Color(0xFFFFD166)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;
  final Paint _statusBadgePaint = Paint()..style = PaintingStyle.fill;
  final Paint _mutationOverlayPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;

  /// Reveals a cloaked enemy so weapons can lock onto it.
  void reveal() {
    isTargetable = true;
  }

  /// Converts this component into an immutable [TargetCandidate] snapshot.
  TargetCandidate toTargetCandidate() {
    final hasAnyMutation =
        isMutated ||
        behavioralMutation != null ||
        game.hiveEngine.activeDamageMutations.isNotEmpty;
    return TargetCandidate(
      id: enemyId,
      x: position.x,
      y: position.y,
      hp: currentHp,
      maxHp: maxHp,
      archetype: stats.archetype,
      isMutated: hasAnyMutation,
      isTargetable: isTargetable && !isDead,
    );
  }

  /// Resolves a structured [DamageRequest] through [AegisHiveGame]'s pipeline.
  HitEvent applyHit(DamageRequest request) {
    return game.processEnemyHit(this, request);
  }

  /// Applies [amount] raw damage (used after resolution or by DoT ticks).
  void applyRawDamage(double amount) {
    if (_hasTerminated || amount <= 0 || !amount.isFinite) {
      return;
    }

    currentHp = math.max(0.0, currentHp - amount);
    _hitFlashTimer = 0.10;

    if (currentHp <= 0) {
      _hasTerminated = true;
      statuses.clear();
      game.onEnemyDefeated(this);
      removeFromParent();
    }
  }

  /// Convenience wrapper applying untyped direct damage.
  void takeDamage(double amount) => applyRawDamage(amount);

  /// Pushes this enemy backward (upward) along the arena.
  void applyKnockback(double deltaY) {
    if (_hasTerminated || deltaY <= 0) {
      return;
    }
    final scaled = deltaY * game.hiveEngine.knockbackMultiplier;
    position.y = math.max(ArenaConstants.spawnY, position.y - scaled);
  }

  /// Pulls this enemy smoothly toward [center] (used by Gravity Vortex).
  void applyPullTowards(Vector2 center, double strength, double dt) {
    if (_hasTerminated || strength <= 0 || dt <= 0) {
      return;
    }
    final scaledStrength = strength * game.hiveEngine.pullForceMultiplier;
    if (scaledStrength <= 0) {
      return;
    }
    final delta = center - position;
    final dist = delta.length;
    if (dist <= 4.0) {
      return;
    }
    final step = math.min(dist - 2.0, scaledStrength * dt);
    delta.scale(step / dist);
    position.add(delta);
    position.x = position.x.clamp(
      stats.radius + 8.0,
      ArenaConstants.worldWidth - stats.radius - 8.0,
    );
    _baseX = position.x;
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (_hasTerminated || !isTargetable) {
      return;
    }
    game.toggleForceFocus(enemyId);
    event.handled = true;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _ageSeconds += dt;
    if (_hitFlashTimer > 0) {
      _hitFlashTimer = math.max(0.0, _hitFlashTimer - dt);
    }

    if (game.isSimulationPaused || _hasTerminated) {
      return;
    }

    final burnDamage = statuses.tick(dt);
    if (burnDamage > 0) {
      applyRawDamage(burnDamage);
      if (_hasTerminated) {
        return;
      }
    }

    var haltedForAcidSpit = false;
    switch (behavioralMutation) {
      case BehavioralMutationId.voidBlinkers:
        if (!_hasBlinked && position.y >= 16.0) {
          _behaviorTimer += dt;
          if (_behaviorTimer >= 0.65) {
            _hasBlinked = true;
            _behaviorTimer = 0.0;
            final fromPos = position.clone();
            position.y = math.max(position.y, 332.0);
            game.world.add(
              ShockwaveRingComponent(
                center: fromPos,
                color: const Color(0xFFC084FC),
                startRadius: 4.0,
                endRadius: 24.0,
                durationSeconds: 0.20,
              ),
            );
            game.world.add(
              ShockwaveRingComponent(
                center: position.clone(),
                color: const Color(0xFFC084FC),
                startRadius: 6.0,
                endRadius: 28.0,
                durationSeconds: 0.24,
              ),
            );
          }
        }
      case BehavioralMutationId.empDisruptors:
        if (position.y >= 110.0) {
          _behaviorTimer += dt;
          if (_behaviorTimer >= _nextEmpTriggerSeconds) {
            _behaviorTimer = 0.0;
            _nextEmpTriggerSeconds = 5.0;
            game.jamHighestLevelTurret(4.0);
            game.world.add(
              ShockwaveRingComponent(
                center: position.clone(),
                color: const Color(0xFF38BDF8),
                startRadius: 8.0,
                endRadius: 46.0,
                durationSeconds: 0.28,
              ),
            );
          }
        }
      case BehavioralMutationId.cloakedStalkers:
        if (!isTargetable && position.y >= ArenaConstants.dangerLineY) {
          reveal();
        }
      case BehavioralMutationId.acidSpitters:
        if (position.y >= 505.0) {
          haltedForAcidSpit = true;
          position.y = 505.0;
          _behaviorTimer += dt;
          if (_behaviorTimer >= _nextAcidShotSeconds) {
            _behaviorTimer = 0.0;
            _nextAcidShotSeconds = 2.6;
            game.applyDirectDomeDamage(4.0 * damageMultiplier);
            game.suppressDomeShieldRegen(4.0);
            game.world.add(
              BeamPolylineVfxComponent(
                points: <Vector2>[
                  position.clone(),
                  Vector2(ArenaConstants.centerX, ArenaConstants.domeTopY),
                ],
                color: const Color(0xFF84CC16),
                strokeWidth: 2.2,
                durationSeconds: 0.20,
              ),
            );
          }
        }
      case null:
        break;
    }

    if (!haltedForAcidSpit) {
      final speedScale =
          statuses.movementSpeedMultiplier *
          game.hiveEngine.enemySpeedMultiplier;
      position.y += stats.moveSpeed * speedScale * dt;
      if (stats.lateralAmplitude > 0) {
        final nextX =
            _baseX +
            math.sin(_ageSeconds * stats.lateralFrequency) *
                stats.lateralAmplitude;
        position.x = nextX.clamp(
          stats.radius + 8.0,
          ArenaConstants.worldWidth - stats.radius - 8.0,
        );
      }
    }

    if (ArenaConstants.hasReachedDome(position.x, position.y, stats.radius)) {
      _hasTerminated = true;
      statuses.clear();
      game.onEnemyReachedDome(this);
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final r = stats.radius;

    final stealthFactor = isCloaked ? 0.35 : 1.0;
    _fillPaint.color = _fillColorFor(stats.archetype)
        .withValues(alpha: stealthFactor);
    _strokePaint.color = _strokeColorFor(stats.archetype)
        .withValues(alpha: stealthFactor);

    _drawSilhouette(canvas, center, r, _fillPaint, _strokePaint);
    _drawMutationOverlays(canvas, center, r);

    if (_hitFlashTimer > 0) {
      final flashAlpha = (_hitFlashTimer / 0.10).clamp(0.0, 1.0);
      _flashPaint.color = Color.fromRGBO(255, 255, 255, flashAlpha * 0.78);
      _drawSilhouette(canvas, center, r, _flashPaint, null);
    }

    if (currentHp < maxHp || stats.isBoss) {
      _drawHpBar(canvas, center, r);
    }

    if (statuses.activeTags.isNotEmpty) {
      _drawStatusBadges(canvas, center, r);
    }

    if (game.runState.forcedTargetEnemyId == enemyId) {
      _drawFocusRing(canvas, center, r + 6.0);
    }
  }

  void _drawMutationOverlays(Canvas canvas, Offset center, double radius) {
    for (final mutation in game.hiveEngine.activeDamageMutations) {
      switch (mutation) {
        case DamageMutationId.carapaceArmor:
          _mutationOverlayPaint.color = const Color(0xFFCBD5E1);
          canvas.drawPath(
            _regularPolygon(center, radius + 3.0, 6, rotation: math.pi / 6),
            _mutationOverlayPaint,
          );
        case DamageMutationId.ablativeFrost:
          _mutationOverlayPaint.color = const Color(0xFF67E8F9);
          for (var i = 0; i < 4; i++) {
            final theta = i * math.pi / 2 + math.pi / 4;
            final p1 = Offset(
              center.dx + (radius - 1.0) * math.cos(theta),
              center.dy + (radius - 1.0) * math.sin(theta),
            );
            final p2 = Offset(
              center.dx + (radius + 5.0) * math.cos(theta),
              center.dy + (radius + 5.0) * math.sin(theta),
            );
            canvas.drawLine(p1, p2, _mutationOverlayPaint);
          }
        case DamageMutationId.groundedShell:
          _mutationOverlayPaint.color = const Color(0xFFF59E0B);
          canvas.drawCircle(center, radius + 3.5, _mutationOverlayPaint);
        case DamageMutationId.refractiveAura:
          _mutationOverlayPaint.color = const Color(0xFFF472B6);
          canvas.drawCircle(center, radius + 4.5, _mutationOverlayPaint);
        case DamageMutationId.phaseMass:
          _mutationOverlayPaint.color = const Color(0xFFA78BFA);
          canvas.drawCircle(center, radius + 4.0, _mutationOverlayPaint);
      }
    }

    switch (behavioralMutation) {
      case BehavioralMutationId.voidBlinkers:
        _mutationOverlayPaint.color = const Color(0xFFD946EF);
        canvas.drawCircle(center, radius + 5.5, _mutationOverlayPaint);
      case BehavioralMutationId.empDisruptors:
        _mutationOverlayPaint.color = const Color(0xFF38BDF8);
        canvas.drawCircle(center, radius + 5.5, _mutationOverlayPaint);
      case BehavioralMutationId.cloakedStalkers:
        _mutationOverlayPaint.color = isCloaked
            ? const Color(0x6694A3B8)
            : const Color(0xCC94A3B8);
        canvas.drawCircle(center, radius + 5.0, _mutationOverlayPaint);
      case BehavioralMutationId.acidSpitters:
        _mutationOverlayPaint.color = const Color(0xFF84CC16);
        canvas.drawCircle(center, radius + 5.0, _mutationOverlayPaint);
      case null:
        break;
    }
  }

  void _drawStatusBadges(Canvas canvas, Offset center, double radius) {
    final tags = statuses.activeTags.toList(growable: false);
    final totalWidth = (tags.length - 1) * 7.0;
    final startX = center.dx - totalWidth / 2;
    final y = center.dy + radius + 5.0;
    for (var i = 0; i < tags.length; i++) {
      _statusBadgePaint.color = AegisHiveGame.colorForElement(tags[i].element);
      canvas.drawCircle(Offset(startX + i * 7.0, y), 2.5, _statusBadgePaint);
    }
  }

  void _drawSilhouette(
    Canvas canvas,
    Offset center,
    double radius,
    Paint fill,
    Paint? stroke,
  ) {
    switch (stats.archetype) {
      case EnemyArchetype.swarmer:
        final path = Path()
          ..moveTo(center.dx, center.dy + radius)
          ..lineTo(center.dx - radius * 0.85, center.dy - radius * 0.75)
          ..lineTo(center.dx + radius * 0.85, center.dy - radius * 0.75)
          ..close();
        canvas.drawPath(path, fill);
        if (stroke != null) {
          canvas.drawPath(path, stroke);
        }
      case EnemyArchetype.flanker:
        final path = Path()
          ..moveTo(center.dx, center.dy + radius)
          ..lineTo(center.dx - radius * 0.95, center.dy - radius * 0.55)
          ..lineTo(center.dx, center.dy - radius * 0.15)
          ..lineTo(center.dx + radius * 0.95, center.dy - radius * 0.55)
          ..close();
        canvas.drawPath(path, fill);
        if (stroke != null) {
          canvas.drawPath(path, stroke);
        }
      case EnemyArchetype.bruiser:
        final hex = _regularPolygon(center, radius, 6, rotation: math.pi / 6);
        canvas.drawPath(hex, fill);
        if (stroke != null) {
          canvas.drawPath(hex, stroke);
        }
      case EnemyArchetype.miniBoss:
        final outer = _regularPolygon(center, radius, 8, rotation: math.pi / 8);
        canvas.drawPath(outer, fill);
        if (stroke != null) {
          canvas.drawPath(outer, stroke);
          final inner = _regularPolygon(
            center,
            radius * 0.55,
            4,
            rotation: _ageSeconds * 1.8,
          );
          canvas.drawPath(inner, stroke);
        }
      case EnemyArchetype.stageBoss:
        final outer = _regularPolygon(
          center,
          radius,
          10,
          rotation: _ageSeconds * 0.6,
        );
        canvas.drawPath(outer, fill);
        if (stroke != null) {
          canvas.drawPath(outer, stroke);
          canvas.drawCircle(center, radius * 0.55, stroke);
        }
    }
  }

  Path _regularPolygon(
    Offset center,
    double radius,
    int sides, {
    double rotation = 0.0,
  }) {
    final path = Path();
    for (var i = 0; i < sides; i++) {
      final theta = rotation + (2 * math.pi * i / sides);
      final px = center.dx + radius * math.cos(theta);
      final py = center.dy + radius * math.sin(theta);
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
    return path;
  }

  void _drawHpBar(Canvas canvas, Offset center, double radius) {
    final barWidth = math.max(radius * 2.1, 24.0);
    const barHeight = 4.0;
    final left = center.dx - barWidth / 2;
    final top = center.dy - radius - 9.0;

    final bgRect = Rect.fromLTWH(left, top, barWidth, barHeight);
    canvas.drawRect(bgRect, _hpBgPaint);

    final ratio = maxHp <= 0 ? 0.0 : (currentHp / maxHp).clamp(0.0, 1.0);
    if (ratio > 0) {
      _hpFillPaint.color = stats.isBoss
          ? const Color(0xFFFBBF24)
          : const Color(0xFF4ADE80);
      canvas.drawRect(
        Rect.fromLTWH(left, top, barWidth * ratio, barHeight),
        _hpFillPaint,
      );
    }
  }

  void _drawFocusRing(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(center, radius, _focusPaint);
    for (var i = 0; i < 4; i++) {
      final theta = _ageSeconds * 2.5 + i * (math.pi / 2);
      final inner = Offset(
        center.dx + (radius - 3.0) * math.cos(theta),
        center.dy + (radius - 3.0) * math.sin(theta),
      );
      final outer = Offset(
        center.dx + (radius + 4.0) * math.cos(theta),
        center.dy + (radius + 4.0) * math.sin(theta),
      );
      canvas.drawLine(inner, outer, _focusPaint);
    }
  }

  static Color _fillColorFor(EnemyArchetype archetype) {
    return switch (archetype) {
      EnemyArchetype.swarmer => const Color(0xFF4A1830),
      EnemyArchetype.flanker => const Color(0xFF3E164E),
      EnemyArchetype.bruiser => const Color(0xFF472A12),
      EnemyArchetype.miniBoss => const Color(0xFF53211B),
      EnemyArchetype.stageBoss => const Color(0xFF601224),
    };
  }

  static Color _strokeColorFor(EnemyArchetype archetype) {
    return switch (archetype) {
      EnemyArchetype.swarmer => const Color(0xFFFF5E84),
      EnemyArchetype.flanker => const Color(0xFFE879F9),
      EnemyArchetype.bruiser => const Color(0xFFFB923C),
      EnemyArchetype.miniBoss => const Color(0xFFFBBF24),
      EnemyArchetype.stageBoss => const Color(0xFFFF3864),
    };
  }
}
