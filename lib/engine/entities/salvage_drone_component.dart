import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../../domain/combat/enemy_archetype.dart';
import '../vfx/beam_vfx_component.dart';
import 'enemy_component.dart';

/// Rare variable-reward Golden Salvage Drone that weaves across the upper
/// battlefield for a limited escape window, rewarding active Tap-to-Focus play.
///
/// Escaping without being destroyed deals zero dome damage and never blocks
/// Stage Boss victory.
class SalvageDroneComponent extends EnemyComponent {
  /// Creates a [SalvageDroneComponent] with [maxHp] and [escapeDurationSeconds].
  SalvageDroneComponent({
    required super.enemyId,
    required super.maxHp,
    required super.startPosition,
    this.escapeDurationSeconds = 9.5,
  }) : _cruiseY = startPosition.y.clamp(125.0, 235.0),
       _directionX = startPosition.x < ArenaConstants.centerX ? 1.0 : -1.0,
       super(
         stats: const EnemyArchetypeStats(
           archetype: EnemyArchetype.flanker,
           displayName: 'Salvage Drone',
           baseHp: 85.0,
           moveSpeed: 0.0,
           domeDamage: 0.0,
           radius: 17.0,
           xpReward: 15,
           scrapReward: 20,
           isBoss: false,
         ),
         damageMultiplier: 0.0,
         isMutated: false,
         behavioralMutation: null,
       );

  /// Seconds before this drone warps away if not destroyed.
  final double escapeDurationSeconds;

  final double _cruiseY;
  double _directionX;
  double _droneAge = 0.0;

  final Paint _goldFillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _goldStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;
  final Paint _timerArcPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2.4;

  @override
  bool get isSalvageDrone => true;

  @override
  Color get archetypeAccentColor => const Color(0xFFFFD166);

  /// Normalized remaining time before warp-out in `[0.0, 1.0]`.
  double get remainingEscapeRatio =>
      (1.0 - (_droneAge / escapeDurationSeconds)).clamp(0.0, 1.0);

  @override
  void update(double dt) {
    if (dt <= 0 || game.isSimulationPaused || isDead) {
      return;
    }
    _droneAge += dt;
    if (_droneAge >= escapeDurationSeconds) {
      // Warps out cleanly with a violet-gold ring and zero dome penalty.
      game.world.add(
        ShockwaveRingComponent(
          center: position.clone(),
          color: const Color(0xFFFFD166),
          startRadius: 6.0,
          endRadius: 34.0,
          durationSeconds: 0.24,
        ),
      );
      removeFromParent();
      return;
    }

    // Horizontal patrol across upper battlefield with smooth sine bobbing.
    position.x += _directionX * 82.0 * dt;
    if (position.x <= 40.0) {
      position.x = 40.0;
      _directionX = 1.0;
    } else if (position.x >= ArenaConstants.worldWidth - 40.0) {
      position.x = ArenaConstants.worldWidth - 40.0;
      _directionX = -1.0;
    }
    position.y = _cruiseY + math.sin(_droneAge * 3.4) * 18.0;

    // Tick status DoTs & squash/hit-flash via base decay (moveSpeed is 0).
    super.update(dt);
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final r = stats.radius;
    final pulse = 0.72 + 0.28 * math.sin(_droneAge * 9.0);

    // Outer shimmering golden beacon & countdown escape arc.
    canvas.drawCircle(
      center,
      r + 5.0 + pulse * 2.5,
      _goldFillPaint
        ..color = const Color(0xFFFFD166).withValues(alpha: 0.16 * pulse),
    );
    _timerArcPaint.color = remainingEscapeRatio < 0.30
        ? const Color(0xFFFB7185)
        : const Color(0xFFFFD166);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r + 5.5),
      -math.pi / 2,
      2 * math.pi * remainingEscapeRatio,
      false,
      _timerArcPaint,
    );

    // Rotating beveled golden treasure hexagon.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(currentScaleX, currentScaleY);
    canvas.rotate(_droneAge * 1.4);

    final hex = Path();
    for (var i = 0; i < 6; i++) {
      final theta = i * (math.pi / 3);
      final px = math.cos(theta) * r;
      final py = math.sin(theta) * r;
      if (i == 0) {
        hex.moveTo(px, py);
      } else {
        hex.lineTo(px, py);
      }
    }
    hex.close();
    canvas.drawPath(hex, _goldFillPaint..color = const Color(0xFF3A2807));
    canvas.drawPath(hex, _goldStrokePaint..color = const Color(0xFFFFD166));

    // Inner spinning radiant diamond core.
    final core = Path()
      ..moveTo(0, -r * 0.56)
      ..lineTo(r * 0.48, 0)
      ..lineTo(0, r * 0.56)
      ..lineTo(-r * 0.48, 0)
      ..close();
    canvas.drawPath(core, _goldFillPaint..color = const Color(0xFFFFE58F));
    canvas.drawCircle(
      Offset.zero,
      3.5,
      _goldFillPaint..color = const Color(0xFFFFFFFF),
    );
    canvas.restore();

    // HP bar above the drone when damaged.
    if (currentHp < maxHp) {
      final ratio = (currentHp / maxHp).clamp(0.0, 1.0);
      final barW = r * 2.2;
      final barRect = Rect.fromLTWH(
        center.dx - barW / 2,
        center.dy - r - 11.0,
        barW,
        3.5,
      );
      canvas.drawRect(barRect, _goldFillPaint..color = const Color(0xCC060C1A));
      canvas.drawRect(
        Rect.fromLTWH(barRect.left, barRect.top, barW * ratio, 3.5),
        _goldFillPaint..color = const Color(0xFFFFD166),
      );
    }

    // Force Focus reticle if locked by player.
    if (game.runState.forcedTargetEnemyId == enemyId) {
      _goldStrokePaint
        ..color = const Color(0xFFFFFFFF)
        ..strokeWidth = 2.0;
      canvas.drawCircle(center, r + 9.0, _goldStrokePaint);
    }
  }
}
