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
  double _squashTimer = 0.0;
  double _squashTargetX = 1.0;
  double _squashTargetY = 1.0;
  double _behaviorTimer = 0.0;
  double _nextEmpTriggerSeconds = 0.8;
  double _nextAcidShotSeconds = 0.5;
  double _bankAngle = 0.0;
  bool _hasBlinked = false;
  bool _hasTerminated = false;

  /// Whether this enemy has already died or impacted the dome.
  bool get isDead => currentHp <= 0 || _hasTerminated;

  /// Whether this enemy is currently hidden in stealth.
  bool get isCloaked => !isTargetable;

  /// Whether this entity is a rare Golden Salvage Drone bonus target.
  bool get isSalvageDrone => false;

  /// Current horizontal squash-and-stretch multiplier (`1.0` at rest).
  double get currentScaleX {
    final t = (_squashTimer / 0.14).clamp(0.0, 1.0);
    return 1.0 + (_squashTargetX - 1.0) * t;
  }

  /// Current vertical squash-and-stretch multiplier (`1.0` at rest).
  double get currentScaleY {
    final t = (_squashTimer / 0.14).clamp(0.0, 1.0);
    return 1.0 + (_squashTargetY - 1.0) * t;
  }

  /// Primary neon hull accent color for death bursts and impact particles.
  Color get archetypeAccentColor => _strokeColorFor(stats.archetype);

  void _triggerSquash({required double scaleX, required double scaleY}) {
    _squashTargetX = scaleX;
    _squashTargetY = scaleY;
    _squashTimer = 0.14;
  }

  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;

  final Paint _detailPaint = Paint()..style = PaintingStyle.fill;
  final Paint _trimPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.4;
  final Paint _flashPaint = Paint()..style = PaintingStyle.fill;
  final Paint _hpBgPaint = Paint()..color = const Color(0xCC060C1A);
  final Paint _hpBorderPaint = Paint()
    ..color = const Color(0x88334155)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9;
  final Paint _hpFillPaint = Paint()..color = const Color(0xFF4ADE80);
  final Paint _focusPaint = Paint()
    ..color = const Color(0xFFFFD166)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;
  final Paint _statusBadgePaint = Paint()..style = PaintingStyle.fill;
  final Paint _mutationOverlayPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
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
    if (_hasTerminated || isDead || isRemoving || !isMounted) {
      return HitEvent(
        targetEnemyId: enemyId,
        element: request.element,
        sourceWeaponId: request.sourceWeaponId,
        rawDamage: 0.0,
        finalDamage: 0.0,
        isCrit: false,
        isKill: false,
        appliedTag: null,
        isReactionDamage: request.isReactionDamage,
        recursionDepth: request.recursionDepth,
        targetX: position.x,
        targetY: position.y,
      );
    }
    return game.processEnemyHit(this, request);
  }

  /// Applies [amount] raw damage (used after resolution or by DoT ticks).
  void applyRawDamage(double amount) {
    if (_hasTerminated || !isMounted || amount <= 0 || !amount.isFinite) {
      return;
    }

    currentHp = math.max(0.0, currentHp - amount);
    _hitFlashTimer = 0.10;
    _triggerSquash(scaleX: 1.18, scaleY: 0.85);

    if (currentHp <= 0) {
      _hasTerminated = true;
      // Record kill telemetry before clearing statuses so controlCoverage
      // accurately observes active control/status tags on the defeated enemy.
      game.onEnemyDefeated(this);
      statuses.clear();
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
    _triggerSquash(scaleX: 0.86, scaleY: 1.20);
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
    if (dt <= 0 || game.isSimulationPaused || _hasTerminated) {
      return;
    }
    _ageSeconds += dt;
    if (_hitFlashTimer > 0) {
      _hitFlashTimer = math.max(0.0, _hitFlashTimer - dt);
    }
    if (_squashTimer > 0) {
      _squashTimer = math.max(0.0, _squashTimer - dt);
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
            _triggerSquash(scaleX: 0.78, scaleY: 1.28);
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
            game.jamHighestLevelTurret(2.6);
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
      final prevX = position.x;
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
      final dx = position.x - prevX;
      final targetBank = dt > 0 ? ((dx / dt) * 0.0045).clamp(-0.32, 0.32) : 0.0;
      _bankAngle += (targetBank - _bankAngle) * math.min(1.0, dt * 10.0);
    } else {
      _bankAngle += (0.0 - _bankAngle) * math.min(1.0, dt * 8.0);
    }

    if (!isSalvageDrone &&
        ArenaConstants.hasReachedDome(position.x, position.y, stats.radius)) {
      _hasTerminated = true;
      statuses.clear();
      game.onEnemyReachedDome(this);
      removeFromParent();
    }
  }

  @override
  void onRemove() {
    _hasTerminated = true;
    statuses.clear();
    final parentGame = findGame();
    if (parentGame is AegisHiveGame) {
      parentGame.unregisterEnemy(this);
    }
    super.onRemove();
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final r = stats.radius;
    final stealthFactor = isCloaked ? 0.35 : 1.0;
    final flashRatio = (_hitFlashTimer / 0.10).clamp(0.0, 1.0);

    _drawBehavioralTelegraph(canvas, center, r);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(_bankAngle);
    canvas.scale(currentScaleX, currentScaleY);

    _fillPaint.color = _fillColorFor(stats.archetype)
        .withValues(alpha: stealthFactor);
    _strokePaint.color = _strokeColorFor(stats.archetype)
        .withValues(alpha: stealthFactor);

    _drawBioMechShip(canvas, r, stealthFactor);
    _drawMutationOverlays(canvas, r, stealthFactor);
    _drawStatusAuras(canvas, r, stealthFactor);

    if (flashRatio > 0.01) {
      _flashPaint.color = Color.fromRGBO(255, 255, 255, flashRatio * 0.72);
      _drawSilhouetteMask(canvas, r, _flashPaint);
    }

    canvas.restore();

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

  void _drawBehavioralTelegraph(Canvas canvas, Offset center, double r) {
    switch (behavioralMutation) {
      case BehavioralMutationId.voidBlinkers:
        if (!_hasBlinked && position.y >= 16.0 && _behaviorTimer > 0.08) {
          final charge = (_behaviorTimer / 0.65).clamp(0.0, 1.0);
          final dy = math.max(0.0, 332.0 - position.y);
          _mutationOverlayPaint
            ..color = const Color(0xFFD946EF)
                .withValues(alpha: 0.25 + 0.65 * charge)
            ..strokeWidth = 1.4 + charge * 1.4;
          canvas.drawLine(
            Offset(center.dx, center.dy + r),
            Offset(center.dx, center.dy + dy),
            _mutationOverlayPaint,
          );
          canvas.drawCircle(
            Offset(center.dx, center.dy + dy),
            6.0 + 5.0 * (1.0 - charge),
            _mutationOverlayPaint,
          );
        }
      case BehavioralMutationId.empDisruptors:
        final timeLeft = _nextEmpTriggerSeconds - _behaviorTimer;
        if (position.y >= 110.0 && timeLeft <= 0.55 && timeLeft >= 0.0) {
          final charge = (1.0 - timeLeft / 0.55).clamp(0.0, 1.0);
          _mutationOverlayPaint
            ..color = const Color(0xFF38BDF8)
                .withValues(alpha: 0.30 + 0.65 * charge)
            ..strokeWidth = 1.8 + charge * 1.6;
          canvas.drawCircle(
            center,
            r + 4.0 + charge * 10.0,
            _mutationOverlayPaint,
          );
        }
      case BehavioralMutationId.acidSpitters:
        if (position.y >= 505.0) {
          final charge = (_behaviorTimer / _nextAcidShotSeconds).clamp(
            0.0,
            1.0,
          );
          final targetLocal = Offset(
            center.dx + (ArenaConstants.centerX - position.x),
            center.dy + (ArenaConstants.domeTopY - position.y),
          );
          _mutationOverlayPaint
            ..color = const Color(0xFF84CC16)
                .withValues(alpha: 0.20 + 0.65 * charge)
            ..strokeWidth = 1.0 + charge * 1.8;
          canvas.drawLine(
            Offset(center.dx, center.dy + r * 0.8),
            targetLocal,
            _mutationOverlayPaint,
          );
        }
      case BehavioralMutationId.cloakedStalkers || null:
        break;
    }
  }

  void _drawMutationOverlays(Canvas canvas, double r, double alphaScale) {
    for (final mutation in game.hiveEngine.activeDamageMutations) {
      switch (mutation) {
        case DamageMutationId.carapaceArmor:
          // Heavy beveled silver-steel chevron armor plates flanking prow & sides.
          final plateColor = const Color(0xFFCBD5E1)
              .withValues(alpha: 0.85 * alphaScale);
          final edgeColor = const Color(0xFF475569)
              .withValues(alpha: 0.90 * alphaScale);
          for (final side in const <double>[-1.0, 1.0]) {
            final guard = Path()
              ..moveTo(side * r * 0.35, r * 1.08)
              ..lineTo(side * r * 1.15, r * 0.25)
              ..lineTo(side * r * 1.05, -r * 0.35)
              ..lineTo(side * r * 0.68, -r * 0.15)
              ..lineTo(side * r * 0.72, r * 0.30)
              ..lineTo(side * r * 0.28, r * 0.82)
              ..close();
            canvas.drawPath(guard, _detailPaint..color = edgeColor);
            canvas.drawPath(
              guard,
              _mutationOverlayPaint
                ..color = plateColor
                ..strokeWidth = 1.4,
            );
          }
        case DamageMutationId.ablativeFrost:
          // 6 crystalline cyan ice spikes radiating symmetrically around hull.
          final iceFill = const Color(0xFF67E8F9)
              .withValues(alpha: 0.72 * alphaScale);
          final iceEdge = const Color(0xFFCFFAFE)
              .withValues(alpha: 0.95 * alphaScale);
          for (var i = 0; i < 6; i++) {
            final theta = i * (math.pi / 3) + math.pi / 6;
            final baseL = Offset(
              math.cos(theta - 0.18) * (r * 0.82),
              math.sin(theta - 0.18) * (r * 0.82),
            );
            final baseR = Offset(
              math.cos(theta + 0.18) * (r * 0.82),
              math.sin(theta + 0.18) * (r * 0.82),
            );
            final tip = Offset(
              math.cos(theta) * (r + 5.5),
              math.sin(theta) * (r + 5.5),
            );
            final spike = Path()
              ..moveTo(baseL.dx, baseL.dy)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(baseR.dx, baseR.dy)
              ..close();
            canvas.drawPath(spike, _detailPaint..color = iceFill);
            canvas.drawPath(
              spike,
              _mutationOverlayPaint
                ..color = iceEdge
                ..strokeWidth = 1.0,
            );
          }
        case DamageMutationId.groundedShell:
          // Insulated amber-copper Faraday arc brackets & 4 grounding studs.
          final amber = const Color(0xFFF59E0B)
              .withValues(alpha: 0.90 * alphaScale);
          final arcRect = Rect.fromCircle(center: Offset.zero, radius: r + 3.5);
          _mutationOverlayPaint
            ..color = amber
            ..strokeWidth = 2.0;
          canvas.drawArc(arcRect, -0.45, 0.90, false, _mutationOverlayPaint);
          canvas.drawArc(
            arcRect,
            math.pi - 0.45,
            0.90,
            false,
            _mutationOverlayPaint,
          );
          for (var i = 0; i < 4; i++) {
            final theta = i * (math.pi / 2) + math.pi / 4;
            canvas.drawCircle(
              Offset(math.cos(theta) * (r + 3.5), math.sin(theta) * (r + 3.5)),
              2.1,
              _detailPaint..color = amber,
            );
          }
        case DamageMutationId.refractiveAura:
          // Shimmering magenta prism hex field + 3 orbiting crystal diamond facets.
          final magenta = const Color(0xFFF472B6)
              .withValues(alpha: 0.78 * alphaScale);
          final hex = _regularPolygon(
            Offset.zero,
            r + 4.5,
            6,
            rotation: _ageSeconds * 0.6,
          );
          canvas.drawPath(
            hex,
            _mutationOverlayPaint
              ..color = magenta
              ..strokeWidth = 1.3,
          );
          for (var i = 0; i < 3; i++) {
            final theta = _ageSeconds * 2.2 + i * (2 * math.pi / 3);
            final p = Offset(
              math.cos(theta) * (r + 5.0),
              math.sin(theta) * (r + 5.0),
            );
            final facet = _regularPolygon(p, 2.8, 4, rotation: theta);
            canvas.drawPath(
              facet,
              _detailPaint
                ..color = const Color(0xFFFDF2F8)
                    .withValues(alpha: 0.90 * alphaScale),
            );
          }
        case DamageMutationId.phaseMass:
          // Translucent ghostly violet phase echo gently drifting behind hull.
          final phaseShift = math.sin(_ageSeconds * 9.0) * 3.5;
          canvas.save();
          canvas.translate(phaseShift, -3.5);
          _detailPaint.color = const Color(0xFFA78BFA)
              .withValues(alpha: 0.28 * alphaScale);
          _drawSilhouetteMask(canvas, r * 0.96, _detailPaint);
          canvas.restore();
      }
    }

    switch (behavioralMutation) {
      case BehavioralMutationId.voidBlinkers:
        // Pulsing violet warp chevrons behind thruster tail (-Y).
        final pulse = 0.55 + 0.45 * math.sin(_ageSeconds * 8.0);
        _mutationOverlayPaint
          ..color = const Color(0xFFD946EF)
              .withValues(alpha: pulse * alphaScale)
          ..strokeWidth = 1.6;
        for (var i = 0; i < 2; i++) {
          final dy = -r - 3.0 - i * 4.5;
          final chev = Path()
            ..moveTo(-r * 0.42, dy + 3.0)
            ..lineTo(0, dy - 2.0)
            ..lineTo(r * 0.42, dy + 3.0);
          canvas.drawPath(chev, _mutationOverlayPaint);
        }
      case BehavioralMutationId.empDisruptors:
        // Crackling jagged cyan static arcs around the outer wings.
        final sign = ((_ageSeconds * 14).floor() % 2 == 0) ? 1.0 : -1.0;
        _mutationOverlayPaint
          ..color = const Color(0xFF38BDF8).withValues(alpha: 0.92 * alphaScale)
          ..strokeWidth = 1.5;
        for (final side in const <double>[-1.0, 1.0]) {
          final arc = Path()
            ..moveTo(side * (r + 1.0), -r * 0.45)
            ..lineTo(side * (r + 5.0), -r * 0.10 + sign * 2.0)
            ..lineTo(side * (r + 2.0), r * 0.20)
            ..lineTo(side * (r + 6.0), r * 0.50 - sign * 2.0);
          canvas.drawPath(arc, _mutationOverlayPaint);
        }
      case BehavioralMutationId.cloakedStalkers:
        // Holographic camouflage scanlines while stealth is engaged.
        if (isCloaked) {
          _mutationOverlayPaint
            ..color = const Color(0x8894A3B8)
            ..strokeWidth = 1.1;
          for (var i = -1; i <= 1; i++) {
            final scanY = i * r * 0.42 + math.sin(_ageSeconds * 6.0 + i) * 1.5;
            canvas.drawLine(
              Offset(-r * 0.9, scanY),
              Offset(r * 0.9, scanY),
              _mutationOverlayPaint,
            );
          }
        }
      case BehavioralMutationId.acidSpitters:
        // Glowing toxic-lime corrosive venom sac + droplet glow at the prow.
        final pulse = 0.72 + 0.28 * math.sin(_ageSeconds * 7.0);
        final sacPos = Offset(0, r * 0.92);
        canvas.drawCircle(
          sacPos,
          math.max(3.6, r * 0.26),
          _detailPaint
            ..color = const Color(0xFF84CC16)
                .withValues(alpha: pulse * alphaScale),
        );
        canvas.drawCircle(
          Offset(0, r * 1.06),
          math.max(1.8, r * 0.13),
          _detailPaint
            ..color = const Color(0xFFD9F99D)
                .withValues(alpha: pulse * alphaScale),
        );
      case null:
        break;
    }
  }

  void _drawStatusAuras(Canvas canvas, double r, double alphaScale) {
    final tags = statuses.activeTags;
    if (tags.isEmpty) {
      return;
    }

    if (tags.contains(StatusTag.burning)) {
      final flicker = 0.7 + 0.3 * math.sin(_ageSeconds * 22.0);
      final flameColor = const Color(0xFFFF7B54)
          .withValues(alpha: 0.75 * flicker * alphaScale);
      for (final side in const <double>[-0.5, 0.5]) {
        final f = Path()
          ..moveTo(side * r - 3.0, -r * 0.3)
          ..lineTo(side * r, -r * 0.85 - flicker * 3.0)
          ..lineTo(side * r + 3.0, -r * 0.3)
          ..close();
        canvas.drawPath(f, _detailPaint..color = flameColor);
      }
    }

    if (tags.contains(StatusTag.shocked)) {
      final jit = ((_ageSeconds * 20).floor() % 2 == 0) ? 2.5 : -2.5;
      _mutationOverlayPaint
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.9 * alphaScale)
        ..strokeWidth = 1.4;
      final bolt = Path()
        ..moveTo(-r * 0.65, -r * 0.2 + jit)
        ..lineTo(-r * 0.15, 0)
        ..lineTo(r * 0.18, -r * 0.25 - jit)
        ..lineTo(r * 0.65, 0);
      canvas.drawPath(bolt, _mutationOverlayPaint);
    }

    if (tags.contains(StatusTag.pulled)) {
      _mutationOverlayPaint
        ..color = const Color(0xFFA78BFA).withValues(alpha: 0.8 * alphaScale)
        ..strokeWidth = 1.5;
      final orbitR = r + 2.5;
      final start = _ageSeconds * 5.0;
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: orbitR),
        start,
        1.7,
        false,
        _mutationOverlayPaint,
      );
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: orbitR),
        start + math.pi,
        1.7,
        false,
        _mutationOverlayPaint,
      );
    }

    if (tags.contains(StatusTag.marked)) {
      _mutationOverlayPaint
        ..color = const Color(0xFFF472B6).withValues(alpha: 0.9 * alphaScale)
        ..strokeWidth = 1.5;
      final d = r + 3.5;
      for (final sx in const <double>[-1.0, 1.0]) {
        for (final sy in const <double>[-1.0, 1.0]) {
          canvas.drawLine(
            Offset(sx * d, sy * d),
            Offset(sx * (d - 4.0), sy * d),
            _mutationOverlayPaint,
          );
          canvas.drawLine(
            Offset(sx * d, sy * d),
            Offset(sx * d, sy * (d - 4.0)),
            _mutationOverlayPaint,
          );
        }
      }
    }

    if (tags.contains(StatusTag.fractured)) {
      _mutationOverlayPaint
        ..color = const Color(0xFFE2E8F0).withValues(alpha: 0.85 * alphaScale)
        ..strokeWidth = 1.2;
      final crack = Path()
        ..moveTo(-r * 0.35, -r * 0.25)
        ..lineTo(-r * 0.05, r * 0.05)
        ..lineTo(r * 0.30, -r * 0.12);
      canvas.drawPath(crack, _mutationOverlayPaint);
    }
  }

  void _drawStatusBadges(Canvas canvas, Offset center, double radius) {
    final tags = statuses.activeTags.toList(growable: false);
    final totalWidth = (tags.length - 1) * 7.0;
    final startX = center.dx - totalWidth / 2;
    final y = center.dy + radius + 5.5;
    for (var i = 0; i < tags.length; i++) {
      final dotCenter = Offset(startX + i * 7.0, y);
      _statusBadgePaint.color = const Color(0xCC050814);
      canvas.drawCircle(dotCenter, 3.1, _statusBadgePaint);
      _statusBadgePaint.color = AegisHiveGame.colorForElement(tags[i].element);
      canvas.drawCircle(dotCenter, 2.2, _statusBadgePaint);
    }
  }

  void _drawBioMechShip(Canvas canvas, double r, double alphaScale) {
    final flicker = 0.75 + 0.25 * math.sin(_ageSeconds * 36.0);
    switch (stats.archetype) {
      case EnemyArchetype.swarmer:
        _drawSwarmerShip(canvas, r, alphaScale, flicker);
      case EnemyArchetype.flanker:
        _drawFlankerShip(canvas, r, alphaScale, flicker);
      case EnemyArchetype.bruiser:
        _drawBruiserShip(canvas, r, alphaScale, flicker);
      case EnemyArchetype.miniBoss:
        _drawMiniBossShip(canvas, r, alphaScale, flicker);
      case EnemyArchetype.stageBoss:
        _drawStageBossShip(canvas, r, alphaScale, flicker);
    }
  }

  void _drawThrusterFlame(
    Canvas canvas,
    Offset base,
    double halfWidth,
    double length,
    Color outerColor,
    double alphaScale,
    double flicker,
  ) {
    final h = length * (0.75 + 0.35 * flicker);
    final outer = Path()
      ..moveTo(base.dx - halfWidth, base.dy)
      ..lineTo(base.dx, base.dy - h)
      ..lineTo(base.dx + halfWidth, base.dy)
      ..close();
    canvas.drawPath(
      outer,
      _detailPaint..color = outerColor.withValues(alpha: 0.72 * alphaScale),
    );
    final core = Path()
      ..moveTo(base.dx - halfWidth * 0.45, base.dy)
      ..lineTo(base.dx, base.dy - h * 0.55)
      ..lineTo(base.dx + halfWidth * 0.45, base.dy)
      ..close();
    canvas.drawPath(
      core,
      _detailPaint
        ..color = const Color(0xFFFFF7ED).withValues(alpha: 0.85 * alphaScale),
    );
  }

  void _drawSwarmerShip(
    Canvas canvas,
    double r,
    double alphaScale,
    double flicker,
  ) {
    // Twin rear ion thruster flames.
    for (final side in const <double>[-0.36, 0.36]) {
      _drawThrusterFlame(
        canvas,
        Offset(side * r, -r * 0.58),
        r * 0.18,
        r * 0.62,
        const Color(0xFFFF5E84),
        alphaScale,
        flicker,
      );
    }

    // Swept sickle bio-wings + central stinger hull facing DOWN (+Y).
    final hull = _swarmerPath(r);
    canvas.drawPath(hull, _fillPaint);
    canvas.drawPath(hull, _strokePaint);

    // Armored dorsal spine ridge + forward predator eye core.
    final spine = Path()
      ..moveTo(0, r * 0.72)
      ..lineTo(r * 0.24, -r * 0.08)
      ..lineTo(0, -r * 0.58)
      ..lineTo(-r * 0.24, -r * 0.08)
      ..close();
    canvas.drawPath(
      spine,
      _detailPaint
        ..color = const Color(0xFF831843).withValues(alpha: 0.9 * alphaScale),
    );
    canvas.drawCircle(
      Offset(0, r * 0.18),
      math.max(2.2, r * 0.22),
      _detailPaint
        ..color = const Color(0xFFFF9EC0).withValues(alpha: 0.95 * alphaScale),
    );
  }

  void _drawFlankerShip(
    Canvas canvas,
    double r,
    double alphaScale,
    double flicker,
  ) {
    // High-speed twin plasma exhausts + subtle wingtip glow dots.
    for (final side in const <double>[-0.34, 0.34]) {
      _drawThrusterFlame(
        canvas,
        Offset(side * r, -r * 0.52),
        r * 0.20,
        r * 0.76,
        const Color(0xFFE879F9),
        alphaScale,
        flicker,
      );
    }

    final hull = _flankerPath(r);
    canvas.drawPath(hull, _fillPaint);
    canvas.drawPath(hull, _strokePaint);

    // Inner obsidian fuselage delta + glowing cyan cockpit visor slit.
    final fuselage = Path()
      ..moveTo(0, r * 0.85)
      ..lineTo(r * 0.32, -r * 0.18)
      ..lineTo(0, -r * 0.42)
      ..lineTo(-r * 0.32, -r * 0.18)
      ..close();
    canvas.drawPath(
      fuselage,
      _detailPaint
        ..color = const Color(0xFF1E1035).withValues(alpha: 0.95 * alphaScale),
    );
    canvas.drawPath(
      fuselage,
      _trimPaint
        ..color = const Color(0xFFF0ABFC).withValues(alpha: 0.7 * alphaScale)
        ..strokeWidth = 1.1,
    );
    // Wingtip plasma emitter nodes.
    for (final side in const <double>[-1.0, 1.0]) {
      canvas.drawCircle(
        Offset(side * r * 1.05, r * 0.15),
        2.0,
        _detailPaint
          ..color = const Color(0xFFF5D0FE).withValues(alpha: 0.9 * alphaScale),
      );
    }
    canvas.drawLine(
      Offset(-r * 0.16, r * 0.28),
      Offset(r * 0.16, r * 0.28),
      _trimPaint
        ..color = const Color(0xFF67E8F9).withValues(alpha: 0.95 * alphaScale)
        ..strokeWidth = 2.0,
    );
  }

  void _drawBruiserShip(
    Canvas canvas,
    double r,
    double alphaScale,
    double flicker,
  ) {
    // Heavy twin amber engine exhausts.
    for (final side in const <double>[-0.36, 0.36]) {
      _drawThrusterFlame(
        canvas,
        Offset(side * r, -r * 0.82),
        r * 0.24,
        r * 0.56,
        const Color(0xFFFB923C),
        alphaScale,
        flicker,
      );
    }

    // Main armored beetle hull + heavy siege prow pincers.
    final hull = _bruiserPath(r);
    canvas.drawPath(hull, _fillPaint);
    canvas.drawPath(hull, _strokePaint);

    // Layered shoulder pauldrons.
    for (final side in const <double>[-1.0, 1.0]) {
      final pauldron = Path()
        ..moveTo(side * r * 0.42, -r * 0.55)
        ..lineTo(side * r * 0.96, -r * 0.18)
        ..lineTo(side * r * 0.88, r * 0.42)
        ..lineTo(side * r * 0.45, r * 0.22)
        ..close();
      canvas.drawPath(
        pauldron,
        _detailPaint
          ..color = const Color(0xFF7C2D12)
              .withValues(alpha: 0.85 * alphaScale),
      );
      canvas.drawPath(
        pauldron,
        _trimPaint
          ..color = const Color(0xFFFDBA74).withValues(alpha: 0.8 * alphaScale)
          ..strokeWidth = 1.2,
      );
    }

    // Forward siege pincers.
    for (final side in const <double>[-1.0, 1.0]) {
      final pincer = Path()
        ..moveTo(side * r * 0.26, r * 0.72)
        ..lineTo(side * r * 0.44, r * 1.12)
        ..lineTo(side * r * 0.14, r * 0.96)
        ..close();
      canvas.drawPath(
        pincer,
        _detailPaint
          ..color = const Color(0xFF9A3412)
              .withValues(alpha: 0.95 * alphaScale),
      );
      canvas.drawPath(
        pincer,
        _trimPaint
          ..color = const Color(0xFFFED7AA).withValues(alpha: 0.9 * alphaScale)
          ..strokeWidth = 1.1,
      );
    }

    // 3 glowing molten magma dorsal reactor vents.
    for (var i = -1; i <= 1; i++) {
      final y = i * r * 0.28;
      canvas.drawCircle(
        Offset(0, y),
        r * 0.14,
        _detailPaint
          ..color = const Color(0xFFFFB703)
              .withValues(alpha: 0.92 * alphaScale),
      );
    }
  }

  void _drawMiniBossShip(
    Canvas canvas,
    double r,
    double alphaScale,
    double flicker,
  ) {
    // Rotating segmented golden shield halo behind Cruiser.
    final haloRect = Rect.fromCircle(center: Offset.zero, radius: r * 1.12);
    _trimPaint
      ..color = const Color(0xFFFBBF24).withValues(alpha: 0.50 * alphaScale)
      ..strokeWidth = 1.8;
    for (var i = 0; i < 4; i++) {
      final start = _ageSeconds * 1.6 + i * (math.pi / 2);
      canvas.drawArc(haloRect, start, 0.85, false, _trimPaint);
    }

    // Triple rear plasma thrusters.
    for (final side in const <double>[-0.56, 0.0, 0.56]) {
      _drawThrusterFlame(
        canvas,
        Offset(side * r, -r * 0.75),
        side == 0.0 ? r * 0.26 : r * 0.16,
        side == 0.0 ? r * 0.68 : r * 0.48,
        const Color(0xFFFBBF24),
        alphaScale,
        flicker,
      );
    }

    // Outrigger wing nacelles connected by glowing amber bridge pylons.
    canvas.drawLine(
      Offset(-r * 0.92, -r * 0.10),
      Offset(r * 0.92, -r * 0.10),
      _trimPaint
        ..color = const Color(0xFFF59E0B).withValues(alpha: 0.85 * alphaScale)
        ..strokeWidth = 3.2,
    );
    for (final side in const <double>[-1.0, 1.0]) {
      final nacelle = Path()
        ..moveTo(side * r * 0.68, -r * 0.62)
        ..lineTo(side * r * 1.02, -r * 0.24)
        ..lineTo(side * r * 0.96, r * 0.58)
        ..lineTo(side * r * 0.66, r * 0.34)
        ..close();
      canvas.drawPath(nacelle, _fillPaint);
      canvas.drawPath(nacelle, _strokePaint);
    }

    // Central Cruiser command hull.
    final coreHull = _miniBossCorePath(r);
    canvas.drawPath(coreHull, _fillPaint);
    canvas.drawPath(coreHull, _strokePaint);

    // Rotating golden bridge reactor + forward command chevron.
    final reactor = _regularPolygon(
      Offset(0, r * 0.08),
      r * 0.34,
      4,
      rotation: _ageSeconds * 2.2,
    );
    canvas.drawPath(
      reactor,
      _detailPaint
        ..color = const Color(0x77FBBF24).withValues(alpha: 0.55 * alphaScale),
    );
    canvas.drawPath(
      reactor,
      _trimPaint
        ..color = const Color(0xFFFEF08A).withValues(alpha: 0.95 * alphaScale)
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(
      Offset(0, r * 0.08),
      r * 0.14,
      _detailPaint
        ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.95 * alphaScale),
    );
  }

  void _drawStageBossShip(
    Canvas canvas,
    double r,
    double alphaScale,
    double flicker,
  ) {
    // Counter-rotating arcane dreadnought halos.
    final outerRect = Rect.fromCircle(center: Offset.zero, radius: r * 1.18);
    _trimPaint
      ..color = const Color(0xFFFF3864).withValues(alpha: 0.45 * alphaScale)
      ..strokeWidth = 2.0;
    for (var i = 0; i < 6; i++) {
      final start = _ageSeconds * 0.8 + i * (math.pi / 3);
      canvas.drawArc(outerRect, start, 0.55, false, _trimPaint);
    }
    final innerRect = Rect.fromCircle(center: Offset.zero, radius: r * 0.82);
    _trimPaint
      ..color = const Color(0xFFFDE047).withValues(alpha: 0.55 * alphaScale)
      ..strokeWidth = 1.4;
    for (var i = 0; i < 4; i++) {
      final start = -_ageSeconds * 1.5 + i * (math.pi / 2);
      canvas.drawArc(innerRect, start, 0.72, false, _trimPaint);
    }

    // Massive triple Leviathan thruster plumes.
    for (final side in const <double>[-0.50, 0.0, 0.50]) {
      _drawThrusterFlame(
        canvas,
        Offset(side * r, -r * 0.74),
        side == 0.0 ? r * 0.28 : r * 0.18,
        side == 0.0 ? r * 0.72 : r * 0.50,
        const Color(0xFFFF3864),
        alphaScale,
        flicker,
      );
    }

    // Massive crescent dreadnought hull.
    final hull = _stageBossPath(r);
    canvas.drawPath(hull, _fillPaint);
    canvas.drawPath(hull, _strokePaint);

    // Tiered inner armor rib + glowing crimson hull energy veins.
    for (final side in const <double>[-1.0, 1.0]) {
      final vein = Path()
        ..moveTo(0, r * 0.10)
        ..lineTo(side * r * 0.54, r * 0.26)
        ..lineTo(side * r * 0.84, r * 0.68);
      canvas.drawPath(
        vein,
        _trimPaint
          ..color = const Color(0xFFFF85A1).withValues(alpha: 0.75 * alphaScale)
          ..strokeWidth = 1.6,
      );
    }

    // Pulsing Leviathan reactor eye.
    final eyePulse = 0.85 + 0.15 * math.sin(_ageSeconds * 5.0);
    final eyeCenter = Offset(0, r * 0.12);
    canvas.drawCircle(
      eyeCenter,
      r * 0.34 * eyePulse,
      _detailPaint
        ..color = const Color(0xFFFF3864).withValues(alpha: 0.45 * alphaScale),
    );
    canvas.drawCircle(
      eyeCenter,
      r * 0.24,
      _detailPaint
        ..color = const Color(0xFFFFB703).withValues(alpha: 0.95 * alphaScale),
    );
    canvas.drawCircle(
      eyeCenter,
      r * 0.12,
      _detailPaint
        ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.95 * alphaScale),
    );
  }

  void _drawSilhouetteMask(Canvas canvas, double r, Paint paint) {
    switch (stats.archetype) {
      case EnemyArchetype.swarmer:
        canvas.drawPath(_swarmerPath(r), paint);
      case EnemyArchetype.flanker:
        canvas.drawPath(_flankerPath(r), paint);
      case EnemyArchetype.bruiser:
        canvas.drawPath(_bruiserPath(r), paint);
      case EnemyArchetype.miniBoss:
        canvas.drawPath(_miniBossCorePath(r), paint);
      case EnemyArchetype.stageBoss:
        canvas.drawPath(_stageBossPath(r), paint);
    }
  }

  Path _swarmerPath(double r) {
    return Path()
      ..moveTo(0, r * 1.05)
      ..lineTo(r * 0.28, r * 0.34)
      ..lineTo(r * 0.96, r * 0.56)
      ..lineTo(r * 0.82, -r * 0.38)
      ..lineTo(r * 0.42, -r * 0.62)
      ..lineTo(0, -r * 0.46)
      ..lineTo(-r * 0.42, -r * 0.62)
      ..lineTo(-r * 0.82, -r * 0.38)
      ..lineTo(-r * 0.96, r * 0.56)
      ..lineTo(-r * 0.28, r * 0.34)
      ..close();
  }

  Path _flankerPath(double r) {
    return Path()
      ..moveTo(0, r * 1.02)
      ..lineTo(r * 0.44, r * 0.22)
      ..lineTo(r * 1.08, r * 0.16)
      ..lineTo(r * 0.66, -r * 0.66)
      ..lineTo(r * 0.18, -r * 0.36)
      ..lineTo(0, -r * 0.68)
      ..lineTo(-r * 0.18, -r * 0.36)
      ..lineTo(-r * 0.66, -r * 0.66)
      ..lineTo(-r * 1.08, r * 0.16)
      ..lineTo(-r * 0.44, r * 0.22)
      ..close();
  }

  Path _bruiserPath(double r) {
    return Path()
      ..moveTo(0, r * 0.95)
      ..lineTo(r * 0.54, r * 0.72)
      ..lineTo(r * 0.98, r * 0.25)
      ..lineTo(r * 0.96, -r * 0.42)
      ..lineTo(r * 0.48, -r * 0.86)
      ..lineTo(-r * 0.48, -r * 0.86)
      ..lineTo(-r * 0.96, -r * 0.42)
      ..lineTo(-r * 0.98, r * 0.25)
      ..lineTo(-r * 0.54, r * 0.72)
      ..close();
  }

  Path _miniBossCorePath(double r) {
    return Path()
      ..moveTo(0, r * 1.05)
      ..lineTo(r * 0.46, r * 0.64)
      ..lineTo(r * 0.58, -r * 0.38)
      ..lineTo(r * 0.30, -r * 0.86)
      ..lineTo(-r * 0.30, -r * 0.86)
      ..lineTo(-r * 0.58, -r * 0.38)
      ..lineTo(-r * 0.46, r * 0.64)
      ..close();
  }

  Path _stageBossPath(double r) {
    return Path()
      ..moveTo(0, r * 1.02)
      ..lineTo(r * 0.38, r * 0.72)
      ..lineTo(r * 0.88, r * 0.82)
      ..lineTo(r * 1.06, r * 0.12)
      ..lineTo(r * 0.96, -r * 0.56)
      ..lineTo(r * 0.42, -r * 0.82)
      ..lineTo(0, -r * 0.66)
      ..lineTo(-r * 0.42, -r * 0.82)
      ..lineTo(-r * 0.96, -r * 0.56)
      ..lineTo(-r * 1.06, r * 0.12)
      ..lineTo(-r * 0.88, r * 0.82)
      ..lineTo(-r * 0.38, r * 0.72)
      ..close();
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
    final barWidth = math.max(radius * 2.2, 26.0);
    final barHeight = stats.isBoss ? 5.5 : 4.2;
    final left = center.dx - barWidth / 2;
    final top = center.dy - radius - 11.0;

    final bgRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, barWidth, barHeight),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(bgRRect, _hpBgPaint);

    final ratio = maxHp <= 0 ? 0.0 : (currentHp / maxHp).clamp(0.0, 1.0);
    if (ratio > 0) {
      _hpFillPaint.color = stats.isBoss
          ? (ratio > 0.4 ? const Color(0xFFFBBF24) : const Color(0xFFFF3864))
          : (ratio > 0.5
                ? const Color(0xFF4ADE80)
                : ratio > 0.25
                ? const Color(0xFFFBBF24)
                : const Color(0xFFFB7185));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth * ratio, barHeight),
          const Radius.circular(2.5),
        ),
        _hpFillPaint,
      );
    }
    canvas.drawRRect(bgRRect, _hpBorderPaint);

    if (stats.isBoss) {
      for (var i = 1; i < 4; i++) {
        final tickX = left + barWidth * (i * 0.25);
        canvas.drawLine(
          Offset(tickX, top),
          Offset(tickX, top + barHeight),
          _hpBorderPaint,
        );
      }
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
