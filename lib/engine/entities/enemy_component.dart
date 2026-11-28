import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/enemy_archetype.dart';
import '../../domain/combat/hit_event.dart';
import '../../domain/combat/run_state.dart';
import '../../domain/combat/status_effect.dart';
import '../../domain/combat/target_selector.dart';
import '../aegis_hive_game.dart';

/// Base procedural enemy entity moving down the 9:16 battlefield toward the dome.
class EnemyComponent extends PositionComponent
    with HasGameReference<AegisHiveGame>, TapCallbacks {
  /// Creates an [EnemyComponent] configured with [stats] and scaled [maxHp].
  EnemyComponent({
    required this.enemyId,
    required this.stats,
    required this.maxHp,
    required Vector2 startPosition,
    this.isMutated = false,
  }) : currentHp = maxHp,
       _baseX = startPosition.x,
       super(
         position: startPosition,
         size: Vector2.all(math.max(stats.radius * 2.4, 44.0)),
         anchor: Anchor.center,
         priority: 10,
       ) {
    _fillPaint.color = _fillColorFor(stats.archetype);
    _strokePaint.color = _strokeColorFor(stats.archetype);
  }

  /// Unique runtime ID used by targeting and Force Focus.
  final String enemyId;

  /// Archetype combat parameters.
  final EnemyArchetypeStats stats;

  /// Maximum HP for this spawned enemy.
  final double maxHp;

  /// Current remaining HP.
  double currentHp;

  /// Whether this enemy holds any active Hive mutation.
  final bool isMutated;

  /// Whether weapons are allowed to target this enemy.
  bool isTargetable = true;

  /// Active elemental status tags attached to this enemy.
  final EnemyStatusContainer statuses = EnemyStatusContainer();

  double _baseX;
  double _ageSeconds = 0.0;
  double _hitFlashTimer = 0.0;
  bool _hasTerminated = false;

  /// Whether this enemy has already died or impacted the dome.
  bool get isDead => currentHp <= 0 || _hasTerminated;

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

  /// Converts this component into an immutable [TargetCandidate] snapshot.
  TargetCandidate toTargetCandidate() {
    return TargetCandidate(
      id: enemyId,
      x: position.x,
      y: position.y,
      hp: currentHp,
      maxHp: maxHp,
      archetype: stats.archetype,
      isMutated: isMutated,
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
    position.y = math.max(ArenaConstants.spawnY, position.y - deltaY);
  }

  /// Pulls this enemy smoothly toward [center] (used by Gravity Vortex).
  void applyPullTowards(Vector2 center, double strength, double dt) {
    if (_hasTerminated || strength <= 0 || dt <= 0) {
      return;
    }
    final delta = center - position;
    final dist = delta.length;
    if (dist <= 4.0) {
      return;
    }
    final step = math.min(dist - 2.0, strength * dt);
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

    if (game.runState.status != RunStatus.active || _hasTerminated) {
      return;
    }

    final burnDamage = statuses.tick(dt);
    if (burnDamage > 0) {
      applyRawDamage(burnDamage);
      if (_hasTerminated) {
        return;
      }
    }

    position.y += stats.moveSpeed * statuses.movementSpeedMultiplier * dt;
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

    _drawSilhouette(canvas, center, r, _fillPaint, _strokePaint);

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
