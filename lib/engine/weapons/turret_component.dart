import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/hit_event.dart';
import '../../domain/weapons/weapon_catalog.dart';
import '../../domain/weapons/weapon_id.dart';
import '../aegis_hive_game.dart';
import '../entities/enemy_component.dart';
import '../feedback/feedback_service.dart';
import '../vfx/beam_vfx_component.dart';
import '../vfx/hazard_zone_component.dart';
import '../vfx/pooled_projectile_component.dart';
import '../vfx/weapon_art_renderer.dart';

/// Mounted turret on one of the 4 Fortress Dome sockets (`T1..T4`).
class TurretComponent extends PositionComponent
    with HasGameReference<AegisHiveGame> {
  /// Creates a [TurretComponent] bound to dome socket [slotIndex] (`0..3`).
  TurretComponent({
    required this.slotIndex,
    required WeaponDefinition initialDefinition,
    int level = 1,
  }) : _definition = initialDefinition,
       _level = level.clamp(1, 5),
       super(
         position: _slotVector(slotIndex),
         size: Vector2.all(36.0),
         anchor: Anchor.center,
         priority: 19,
       );

  /// Dome turret socket index (`0..3`).
  final int slotIndex;

  WeaponDefinition _definition;
  int _level;
  int _weaponGeneration = 0;
  double _cooldownSeconds = 0.0;
  double _jamRemainingSeconds = 0.0;
  double _jamDurationTotal = 1.0;
  double _jamImmunityRemaining = 0.0;
  double _sweepPhase = 0.0;
  double _aimAngle = 0.0;
  double _recoilOffset = 0.0;
  double _muzzleFlashTimer = 0.0;
  String? _focusTargetId;
  int _focusRampStacks = 0;

  /// Generation counter incremented whenever this turret swaps weapons.
  int get weaponGeneration => _weaponGeneration;

  /// Active [WeaponDefinition] mounted in this slot.
  WeaponDefinition get definition => _definition;

  /// Current upgrade level (`1..5`).
  int get level => _level;

  /// Current stats for [_level].
  WeaponLevelStats get stats => _definition.statsForLevel(_level);

  /// Whether this turret is currently jammed by an EMP effect.
  bool get isJammed => _jamRemainingSeconds > 0;

  /// Whether this turret currently has post-jam EMP immunity grace.
  bool get isJamImmune => _jamImmunityRemaining > 0;

  /// Whether an EMP Disruptor can currently jam this turret.
  bool get canBeJammed => !isJammed && !isJamImmune;

  /// Remaining EMP jam progress in `[0.0, 1.0]` for the visual jam countdown ring.
  double get jamProgress => isJammed && _jamDurationTotal > 0
      ? (_jamRemainingSeconds / _jamDurationTotal).clamp(0.0, 1.0)
      : 0.0;

  final Paint _socketGlowPaint = Paint()..style = PaintingStyle.fill;
  final Paint _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  final Paint _jamArcPaint = Paint()
    ..color = const Color(0xFF38BDF8)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2.6;
  final Paint _pipPaint = Paint();

  static Vector2 _slotVector(int index) {
    final pos = ArenaConstants.turretSlotPosition(index);
    return Vector2(pos.x, pos.y);
  }

  /// Replaces the mounted weapon with [nextDefinition] at [level].
  void setWeapon(WeaponDefinition nextDefinition, {int level = 1}) {
    _weaponGeneration++;
    _definition = nextDefinition;
    _level = level.clamp(1, 5);
    _cooldownSeconds = 0.0;
    _recoilOffset = 0.0;
    _muzzleFlashTimer = 0.0;
    _focusTargetId = null;
    _focusRampStacks = 0;
  }

  /// Upgrades the mounted weapon by 1 level up to Lv.5.
  void upgrade() {
    if (_level < 5) {
      _level++;
    }
  }

  /// Temporarily disables this turret for [seconds] unless protected by grace.
  void jam(double seconds) {
    if (!canBeJammed || seconds <= 0) {
      return;
    }
    _jamRemainingSeconds = seconds;
    _jamDurationTotal = seconds;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0 || game.isSimulationPaused) {
      return;
    }

    _sweepPhase += dt;
    if (_recoilOffset > 0) {
      _recoilOffset = math.max(0.0, _recoilOffset - 28.0 * dt);
    }
    if (_muzzleFlashTimer > 0) {
      _muzzleFlashTimer = math.max(0.0, _muzzleFlashTimer - dt);
    }
    if (_jamImmunityRemaining > 0) {
      _jamImmunityRemaining = math.max(0.0, _jamImmunityRemaining - dt);
    }

    if (_jamRemainingSeconds > 0) {
      _jamRemainingSeconds = math.max(0.0, _jamRemainingSeconds - dt);
      if (_jamRemainingSeconds <= 0.0) {
        // Grant 3.0s EMP immunity after recovering so multiple disruptors never perma-jam.
        _jamImmunityRemaining = 3.0;
      }
      return;
    }

    _cooldownSeconds = math.max(
      0.0,
      _cooldownSeconds - dt * game.fireRateMultiplier,
    );

    var target = game.selectCurrentTarget();
    if (target == null &&
        (_definition.id == WeaponId.gravityVortex ||
            _definition.id == WeaponId.flamewheel ||
            _definition.id == WeaponId.prismLaser)) {
      target = _nearestCloakedEnemy();
    }

    if (target != null && target.position.distanceTo(position) <= stats.range) {
      final desiredAngle =
          (math.atan2(
                    target.position.y - position.y,
                    target.position.x - position.x,
                  ) +
                  math.pi / 2)
              .clamp(-1.35, 1.35);
      _aimAngle += (desiredAngle - _aimAngle) * math.min(1.0, dt * 10.0);
    } else {
      _aimAngle += (0.0 - _aimAngle) * math.min(1.0, dt * 3.0);
    }

    if (_cooldownSeconds > 0) {
      return;
    }

    if (target == null) {
      _focusTargetId = null;
      _focusRampStacks = 0;
      return;
    }

    if (target.position.distanceTo(position) > stats.range) {
      return;
    }

    _cooldownSeconds = stats.fireIntervalSeconds;
    _fireWeapon(target);
  }

  void _fireWeapon(EnemyComponent primaryTarget) {
    final s = stats;
    final dir = (primaryTarget.position - position).normalized();
    final baseAngle = math.atan2(dir.y, dir.x);
    _aimAngle = (baseAngle + math.pi / 2).clamp(-1.35, 1.35);
    _recoilOffset = 4.0;
    _muzzleFlashTimer = 0.11;
    final elementColor = AegisHiveGame.colorForElement(_definition.element);
    game.feedbackService.playSfx(
      turretFireSfxForElement(_definition.element),
      pitchScale: 0.96 + (_level * 0.03),
      volume: 0.82,
    );

    switch (_definition.deliveryKind) {
      case WeaponDeliveryKind.coneProjectiles:
        _fireAeroShotgun(s, baseAngle);
      case WeaponDeliveryKind.piercingRail:
        _fireHyperRailgun(s, dir, elementColor);
      case WeaponDeliveryKind.bouncingSawblade:
        _fireFlamewheel(s, baseAngle);
      case WeaponDeliveryKind.missileSalvo:
        _fireSkyBarrage(s, primaryTarget);
      case WeaponDeliveryKind.chainLightning:
        _fireTeslaCoil(s, primaryTarget, elementColor);
      case WeaponDeliveryKind.skyBolt:
        _fireStormSpire(s, primaryTarget, elementColor);
      case WeaponDeliveryKind.sweepingBeam:
        _firePrismLaser(s, primaryTarget, baseAngle, elementColor);
      case WeaponDeliveryKind.lockOnBeam:
        _fireFocusBeam(s, primaryTarget, elementColor);
      case WeaponDeliveryKind.homingSwarm:
        _fireHivePod(s, primaryTarget, baseAngle);
      case WeaponDeliveryKind.gravityWell:
        _fireGravityVortex(s, primaryTarget);
    }
  }

  void _fireAeroShotgun(WeaponLevelStats s, double baseAngle) {
    final count = s.projectileCount;
    const spread = 0.56;
    for (var i = 0; i < count; i++) {
      if (!game.canSpawnPooledProjectile) {
        break;
      }
      final offset = count == 1 ? 0.0 : (i / (count - 1) - 0.5) * spread;
      final theta = baseAngle + offset;
      final velocity = Vector2(math.cos(theta), math.sin(theta)) * 490.0;
      final pellet = game.projectilePool.acquire()
        ..configure(
          pool: game.projectilePool,
          kind: ProjectileKind.pellet,
          element: _definition.element,
          sourceWeaponId: _definition.id,
          statusTag: _definition.statusTag,
          startPosition: position.clone(),
          velocity: velocity,
          speed: 490.0,
          damage: s.damage,
          critChance: s.critChance,
          critMultiplier: s.critMultiplier,
          statusDuration: s.statusDurationSeconds,
          statusPotency: s.statusPotency,
          hitRadius: 5.0,
          areaRadius: s.areaRadius,
          specialPower: s.specialPower,
          dropMineOnHit: i == count ~/ 2,
          lifetimeSeconds: 1.4,
          ownerTurret: this,
          ownerGeneration: _weaponGeneration,
        );
      game.world.add(pellet);
    }
  }

  void _fireHyperRailgun(
    WeaponLevelStats s,
    Vector2 initialDir,
    Color elementColor,
  ) {
    final points = <Vector2>[position.clone()];
    final hitIds = <String>{};

    var currentOrigin = position.clone();
    var dir = initialDir.clone()..normalize();
    final maxSegments = 1 + s.projectileCount;

    for (var seg = 0; seg < maxSegments; seg++) {
      final hitWall = _raycastToArenaBounds(currentOrigin, dir);
      final segmentEnd = hitWall.point;
      points.add(segmentEnd.clone());

      for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
        if (!enemy.isMounted ||
            enemy.isDead ||
            hitIds.contains(enemy.enemyId)) {
          continue;
        }
        final dist = _distancePointToSegment(
          enemy.position,
          currentOrigin,
          segmentEnd,
        );
        if (dist <= enemy.stats.radius + s.areaRadius) {
          hitIds.add(enemy.enemyId);
          enemy.applyHit(_buildRequest(enemy, s.damage, s));
        }
      }

      if (hitWall.normal == null) {
        break;
      }
      currentOrigin = segmentEnd;
      // Reflect velocity vector across wall normal.
      final n = hitWall.normal!;
      final dot = dir.dot(n);
      dir = (dir - n * (2 * dot))..normalize();
    }

    game.world.add(
      BeamPolylineVfxComponent(
        points: points,
        color: elementColor,
        strokeWidth: 3.4,
        durationSeconds: 0.22,
      ),
    );
  }

  void _fireFlamewheel(WeaponLevelStats s, double baseAngle) {
    final count = s.projectileCount;
    for (var i = 0; i < count; i++) {
      if (!game.canSpawnPooledProjectile) {
        break;
      }
      final offset = count == 1 ? 0.0 : (i / (count - 1) - 0.5) * 0.45;
      final theta = baseAngle + offset;
      final velocity = Vector2(math.cos(theta), math.sin(theta)) * 310.0;
      final blade = game.projectilePool.acquire()
        ..configure(
          pool: game.projectilePool,
          kind: ProjectileKind.sawblade,
          element: _definition.element,
          sourceWeaponId: _definition.id,
          statusTag: _definition.statusTag,
          startPosition: position.clone(),
          velocity: velocity,
          speed: 310.0,
          damage: s.damage,
          critChance: s.critChance,
          critMultiplier: s.critMultiplier,
          statusDuration: s.statusDurationSeconds,
          statusPotency: s.statusPotency,
          hitRadius: 11.0,
          areaRadius: s.areaRadius,
          specialPower: s.specialPower,
          bouncesRemaining: s.specialPower.round(),
          lifetimeSeconds: 4.5,
          ownerTurret: this,
          ownerGeneration: _weaponGeneration,
        );
      game.world.add(blade);
    }
  }

  void _fireSkyBarrage(WeaponLevelStats s, EnemyComponent primaryTarget) {
    final enemies = game.activeEnemies
        .where((e) => e.isMounted && !e.isDead)
        .toList(growable: false);
    if (enemies.isEmpty) {
      return;
    }

    for (var i = 0; i < s.projectileCount; i++) {
      if (!game.canSpawnPooledProjectile) {
        break;
      }
      final target = i == 0 ? primaryTarget : enemies[i % enemies.length];
      final angleOffset = (i - (s.projectileCount - 1) / 2) * 0.26;
      final launchAngle = -math.pi / 2 + angleOffset;
      final velocity =
          Vector2(math.cos(launchAngle), math.sin(launchAngle)) * 340.0;
      final missile = game.projectilePool.acquire()
        ..configure(
          pool: game.projectilePool,
          kind: ProjectileKind.missile,
          element: _definition.element,
          sourceWeaponId: _definition.id,
          statusTag: _definition.statusTag,
          startPosition: position.clone(),
          velocity: velocity,
          speed: 340.0,
          damage: s.damage,
          critChance: s.critChance,
          critMultiplier: s.critMultiplier,
          statusDuration: s.statusDurationSeconds,
          statusPotency: s.statusPotency,
          hitRadius: 7.0,
          areaRadius: s.areaRadius,
          specialPower: s.specialPower,
          targetEnemy: target,
          lifetimeSeconds: 3.5,
          ownerTurret: this,
          ownerGeneration: _weaponGeneration,
        );
      game.world.add(missile);
    }
  }

  void _fireTeslaCoil(
    WeaponLevelStats s,
    EnemyComponent primaryTarget,
    Color elementColor,
  ) {
    final chainPoints = <Vector2>[position.clone()];
    final visited = <String>{};

    EnemyComponent? current = primaryTarget;
    var hopDamage = s.damage;

    for (var hop = 0; hop < s.projectileCount && current != null; hop++) {
      if (!current.isMounted || current.isDead) {
        break;
      }
      visited.add(current.enemyId);
      chainPoints.add(current.position.clone());
      current.applyHit(_buildRequest(current, hopDamage, s));

      hopDamage *= s.specialPower;
      current = _nearestUnvisitedEnemy(
        from: current.position,
        maxRadius: s.areaRadius,
        visitedIds: visited,
      );
    }

    game.world.add(
      BeamPolylineVfxComponent(
        points: chainPoints,
        color: elementColor,
        strokeWidth: 2.8,
        durationSeconds: 0.16,
        jagged: true,
      ),
    );
  }

  void _fireStormSpire(
    WeaponLevelStats s,
    EnemyComponent primaryTarget,
    Color elementColor,
  ) {
    final targets = <EnemyComponent>[primaryTarget];
    for (final enemy in game.activeEnemies) {
      if (targets.length >= s.projectileCount) {
        break;
      }
      if (enemy.isMounted &&
          !enemy.isDead &&
          enemy.enemyId != primaryTarget.enemyId) {
        targets.add(enemy);
      }
    }

    for (final target in targets) {
      final strikePos = target.position.clone();
      game.world.add(
        BeamPolylineVfxComponent(
          points: <Vector2>[Vector2(strikePos.x, 0), strikePos],
          color: elementColor,
          strokeWidth: 4.0,
          durationSeconds: 0.22,
          jagged: true,
        ),
      );
      game.world.add(
        ShockwaveRingComponent(
          center: strikePos,
          color: elementColor,
          startRadius: 6.0,
          endRadius: s.areaRadius,
          durationSeconds: 0.24,
        ),
      );

      for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
        if (!enemy.isMounted || enemy.isDead) {
          continue;
        }
        final dx = (enemy.position.x - strikePos.x).abs();
        if (dx <= s.areaRadius + enemy.stats.radius) {
          final dmg = enemy.enemyId == target.enemyId
              ? s.damage
              : s.damage * s.specialPower;
          enemy.applyHit(_buildRequest(enemy, dmg, s));
        }
      }
    }
  }

  void _firePrismLaser(
    WeaponLevelStats s,
    EnemyComponent primaryTarget,
    double baseAngle,
    Color elementColor,
  ) {
    final sweepOffset = math.sin(_sweepPhase * 3.0) * 0.18;
    final sweepAngle = baseAngle + sweepOffset;
    final dir = Vector2(math.cos(sweepAngle), math.sin(sweepAngle));
    final beamEnd = position + dir * s.range;

    game.world.add(
      BeamPolylineVfxComponent(
        points: <Vector2>[position.clone(), primaryTarget.position.clone()],
        color: elementColor,
        strokeWidth: 3.2,
        durationSeconds: 0.18,
      ),
    );

    final primaryPos = primaryTarget.position.clone();
    game.revealCloakedEnemiesNear(primaryPos, s.areaRadius);
    primaryTarget.applyHit(_buildRequest(primaryTarget, s.damage, s));

    // Refract split rays to nearby targets (or fan rays if single target).
    var splits = 0;
    for (final enemy in List<EnemyComponent>.of(game.activeEnemies)) {
      if (splits >= s.projectileCount) {
        break;
      }
      if (!enemy.isMounted ||
          enemy.isDead ||
          enemy.enemyId == primaryTarget.enemyId) {
        continue;
      }
      final dist = enemy.position.distanceTo(primaryPos);
      if (dist <= s.areaRadius ||
          _distancePointToSegment(enemy.position, position, beamEnd) <=
              enemy.stats.radius + 14.0) {
        splits++;
        game.world.add(
          BeamPolylineVfxComponent(
            points: <Vector2>[primaryPos, enemy.position.clone()],
            color: const Color(0xFFF472B6),
            strokeWidth: 2.2,
            durationSeconds: 0.16,
          ),
        );
        enemy.applyHit(_buildRequest(enemy, s.damage * s.specialPower, s));
      }
    }
  }

  void _fireFocusBeam(
    WeaponLevelStats s,
    EnemyComponent primaryTarget,
    Color elementColor,
  ) {
    if (_focusTargetId == primaryTarget.enemyId) {
      _focusRampStacks = math.min(_focusRampStacks + 1, 10);
    } else {
      _focusTargetId = primaryTarget.enemyId;
      _focusRampStacks = 0;
    }

    final maxMult = s.specialPower;
    final rampFactor = 1.0 + ((maxMult - 1.0) * (_focusRampStacks / 10.0));
    final damage = s.damage * rampFactor;

    game.world.add(
      BeamPolylineVfxComponent(
        points: <Vector2>[position.clone(), primaryTarget.position.clone()],
        color: elementColor,
        strokeWidth: 2.2 + (_focusRampStacks * 0.28),
        durationSeconds: s.fireIntervalSeconds * 1.15,
      ),
    );

    primaryTarget.applyHit(_buildRequest(primaryTarget, damage, s));
  }

  void _fireHivePod(
    WeaponLevelStats s,
    EnemyComponent primaryTarget,
    double baseAngle,
  ) {
    for (var i = 0; i < s.projectileCount; i++) {
      if (!game.canSpawnPooledProjectile) {
        break;
      }
      final offset = s.projectileCount == 1
          ? 0.0
          : (i / (s.projectileCount - 1) - 0.5) * 0.85;
      final theta = baseAngle + offset;
      final velocity = Vector2(math.cos(theta), math.sin(theta)) * 285.0;
      final wasp = game.projectilePool.acquire()
        ..configure(
          pool: game.projectilePool,
          kind: ProjectileKind.wasp,
          element: _definition.element,
          sourceWeaponId: _definition.id,
          statusTag: _definition.statusTag,
          startPosition: position.clone(),
          velocity: velocity,
          speed: 285.0,
          damage: s.damage,
          critChance: s.critChance,
          critMultiplier: s.critMultiplier,
          statusDuration: s.statusDurationSeconds,
          statusPotency: s.statusPotency,
          hitRadius: 5.5,
          areaRadius: s.areaRadius,
          specialPower: s.specialPower,
          canSplit: true,
          targetEnemy: primaryTarget,
          lifetimeSeconds: 4.0,
          ownerTurret: this,
          ownerGeneration: _weaponGeneration,
        );
      game.world.add(wasp);
    }
  }

  void _fireGravityVortex(WeaponLevelStats s, EnemyComponent primaryTarget) {
    game.world.add(
      HazardZoneComponent(
        kind: HazardZoneKind.gravityWell,
        center: primaryTarget.position.clone(),
        element: _definition.element,
        sourceWeaponId: _definition.id,
        radius: s.areaRadius,
        damage: s.damage,
        durationSeconds: 3.4,
        tickIntervalSeconds: 0.40,
        statusDurationSeconds: s.statusDurationSeconds,
        statusPotency: s.statusPotency,
        pullStrength: s.specialPower,
      ),
    );
  }

  DamageRequest _buildRequest(
    EnemyComponent enemy,
    double damage,
    WeaponLevelStats s,
  ) {
    return DamageRequest(
      targetEnemyId: enemy.enemyId,
      baseDamage: damage,
      element: _definition.element,
      sourceWeaponId: _definition.id,
      critChance: s.critChance,
      critMultiplier: s.critMultiplier,
      appliedStatusTag: _definition.statusTag,
      statusDurationSeconds: s.statusDurationSeconds,
      statusPotency: s.statusPotency,
      targetX: enemy.position.x,
      targetY: enemy.position.y,
    );
  }

  EnemyComponent? _nearestCloakedEnemy() {
    EnemyComponent? best;
    var bestDistSq = stats.range * stats.range;
    for (final enemy in game.activeEnemies) {
      if (!enemy.isMounted || enemy.isDead || !enemy.isCloaked) {
        continue;
      }
      final distSq = enemy.position.distanceToSquared(position);
      if (distSq <= bestDistSq) {
        bestDistSq = distSq;
        best = enemy;
      }
    }
    return best;
  }

  EnemyComponent? _nearestUnvisitedEnemy({
    required Vector2 from,
    required double maxRadius,
    required Set<String> visitedIds,
  }) {
    EnemyComponent? best;
    var bestDistSq = maxRadius * maxRadius;
    for (final enemy in game.activeEnemies) {
      if (!enemy.isMounted ||
          enemy.isDead ||
          visitedIds.contains(enemy.enemyId)) {
        continue;
      }
      final distSq = enemy.position.distanceToSquared(from);
      if (distSq <= bestDistSq) {
        bestDistSq = distSq;
        best = enemy;
      }
    }
    return best;
  }

  ({Vector2 point, Vector2? normal}) _raycastToArenaBounds(
    Vector2 origin,
    Vector2 dir,
  ) {
    var minT = double.infinity;
    Vector2? normal;

    if (dir.x < -1e-6) {
      final t = (4.0 - origin.x) / dir.x;
      if (t > 1.0 && t < minT) {
        minT = t;
        normal = Vector2(1, 0);
      }
    } else if (dir.x > 1e-6) {
      final t = (ArenaConstants.worldWidth - 4.0 - origin.x) / dir.x;
      if (t > 1.0 && t < minT) {
        minT = t;
        normal = Vector2(-1, 0);
      }
    }

    if (dir.y < -1e-6) {
      final t = (4.0 - origin.y) / dir.y;
      if (t > 1.0 && t < minT) {
        minT = t;
        normal = Vector2(0, 1);
      }
    } else if (dir.y > 1e-6) {
      final t = (ArenaConstants.worldHeight - 4.0 - origin.y) / dir.y;
      if (t > 1.0 && t < minT) {
        minT = t;
        normal = null;
      }
    }

    if (!minT.isFinite) {
      return (point: origin + dir * 800.0, normal: null);
    }
    return (point: origin + dir * minT, normal: normal);
  }

  double _distancePointToSegment(Vector2 p, Vector2 a, Vector2 b) {
    final ab = b - a;
    final lenSq = ab.length2;
    if (lenSq <= 1e-6) {
      return p.distanceTo(a);
    }
    final t = ((p - a).dot(ab) / lenSq).clamp(0.0, 1.0);
    final proj = a + ab * t;
    return p.distanceTo(proj);
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final color = isJammed
        ? const Color(0xFF64748B)
        : AegisHiveGame.colorForElement(_definition.element);

    // Subtle glowing elemental recess beneath turret socket.
    canvas.drawCircle(
      center,
      16.0,
      _socketGlowPaint..color = color.withValues(alpha: 0.14),
    );
    _ringPaint.color = (_level >= 2 && !isJammed)
        ? Color.lerp(color, const Color(0xFFFFD166), 0.45)!
        : color.withValues(alpha: 0.72);
    canvas.drawCircle(center, 15.2, _ringPaint);
    if (isJammed && jamProgress > 0.0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 17.4),
        -math.pi / 2,
        2 * math.pi * jamProgress,
        false,
        _jamArcPaint,
      );
    }

    // Rotated, recoiling mechanical turret weapon assembly.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(_aimAngle);
    WeaponArtRenderer.drawTurretWeapon(
      canvas,
      weaponId: _definition.id,
      accentColor: color,
      radius: 14.5,
      timeSeconds: _sweepPhase,
      recoilOffset: _recoilOffset,
      muzzleFlash: (_muzzleFlashTimer / 0.11).clamp(0.0, 1.0),
      isJammed: isJammed,
    );
    canvas.restore();

    // Draw 1..5 golden upgrade pips cleanly below turret socket.
    final totalWidth = (_level - 1) * 5.2;
    final startX = center.dx - totalWidth / 2;
    _pipPaint.color = const Color(0xFFFFD166);
    for (var i = 0; i < _level; i++) {
      canvas.drawCircle(
        Offset(startX + i * 5.2, center.dy + 17.5),
        1.8,
        _pipPaint,
      );
    }
  }
}
