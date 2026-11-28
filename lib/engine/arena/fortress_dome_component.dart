import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../domain/arena_constants.dart';
import '../aegis_hive_game.dart';

/// Procedural Fortress Dome arc, curved Shield/HP bars, Guardian hub,
/// 4 positional turret mounts (T1..T4), and Danger Line.
class FortressDomeComponent extends PositionComponent
    with HasGameReference<AegisHiveGame> {
  /// Creates the Fortress Dome layer spanning the fixed 450x800 arena.
  FortressDomeComponent()
    : _turretMountPositions = List<Vector2>.unmodifiable(
        List<Vector2>.generate(4, (index) {
          final slot = ArenaConstants.turretSlotPosition(index);
          return Vector2(slot.x, slot.y);
        }),
      ),
      _slotLabels = List<TextPainter>.generate(4, (index) {
        final painter = TextPainter(
          text: TextSpan(
            text: 'T${index + 1}',
            style: const TextStyle(
              color: Color(0xFF9EE8FF),
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        return painter;
      }),
      super(
        position: Vector2.zero(),
        size: Vector2(ArenaConstants.worldWidth, ArenaConstants.worldHeight),
        anchor: Anchor.topLeft,
        priority: 0,
      );

  static const Rect _arenaRect = Rect.fromLTWH(
    0,
    0,
    ArenaConstants.worldWidth,
    ArenaConstants.worldHeight,
  );

  static const double _arcHalfSpan = 1.04;
  static const double _arcStartAngle = -math.pi / 2 - _arcHalfSpan;
  static const double _arcSweepAngle = _arcHalfSpan * 2;

  static const Offset _domeCenter = Offset(
    ArenaConstants.domeCenterX,
    ArenaConstants.domeCenterY,
  );

  static final Rect _domeOuterRect = Rect.fromCircle(
    center: _domeCenter,
    radius: ArenaConstants.domeRadius,
  );

  static final Rect _domeHpRect = Rect.fromCircle(
    center: _domeCenter,
    radius: ArenaConstants.domeRadius - 12.0,
  );

  final List<Vector2> _turretMountPositions;
  final List<TextPainter> _slotLabels;

  double _pulseTime = 0.0;
  double _damageFlashTimer = 0.0;

  /// Logical world positions for turret slots T1..T4.
  List<Vector2> get turretMountPositions => _turretMountPositions;

  /// Logical world position for the central Guardian weapon hub.
  Vector2 get guardianPosition =>
      Vector2(ArenaConstants.guardianX, ArenaConstants.guardianY);

  /// Triggers a brief red-white impact flash along the dome perimeter.
  void triggerDamagePulse() {
    _damageFlashTimer = 0.25;
  }

  final Paint _dangerLinePaint = Paint()
    ..color = const Color(0x66FF5470)
    ..strokeWidth = 1.5;

  final Paint _dangerGlowPaint = Paint()
    ..color = const Color(0x28FF5470)
    ..strokeWidth = 4.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

  final Paint _domeFillPaint = Paint()..color = const Color(0xDD09142B);

  final Paint _domeRimPaint = Paint()
    ..color = const Color(0xFF1D4E73)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  final Paint _domeTrackPaint = Paint()
    ..color = const Color(0x331E293B)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 6.0;

  final Paint _shieldArcGlowPaint = Paint()
    ..color = const Color(0x5538BDF8)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 10.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  final Paint _shieldArcPaint = Paint()
    ..color = const Color(0xFF38BDF8)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 5.0;

  final Paint _hpArcPaint = Paint()
    ..color = const Color(0xFF34D399)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 4.5;

  final Paint _damageRimPaint = Paint()
    ..color = const Color(0xFFFF6B81)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.5;

  final Paint _mountFillPaint = Paint()..color = const Color(0xFF0E1D3A);

  final Paint _mountRingPaint = Paint()
    ..color = const Color(0xFF56CCF2)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;

  final Paint _hubGlowPaint = Paint()
    ..color = const Color(0x4438BDF8)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

  final Paint _hubRingPaint = Paint()
    ..color = const Color(0xFF7CE8FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;

  final Paint _tetherGlowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 6.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

  final Paint _tetherRailPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.3;

  final TextPainter _dangerLabelPainter = TextPainter(
    text: const TextSpan(
      text: 'DANGER LINE',
      style: TextStyle(
        color: Color(0x88FF6B81),
        fontSize: 8.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.8,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void update(double dt) {
    super.update(dt);
    _pulseTime += dt;
    if (_damageFlashTimer > 0) {
      _damageFlashTimer = math.max(0.0, _damageFlashTimer - dt);
    }
  }

  @override
  void render(Canvas canvas) {
    _renderDangerLine(canvas);

    canvas.save();
    canvas.clipRect(_arenaRect);

    // Armored Fortress Dome body and structural inner rim.
    canvas.drawCircle(_domeCenter, ArenaConstants.domeRadius, _domeFillPaint);
    canvas.drawCircle(_domeCenter, ArenaConstants.domeRadius, _domeRimPaint);

    final runState = game.runState;

    // Curved Energy Shield arc along the outer perimeter.
    canvas.drawArc(
      _domeOuterRect,
      _arcStartAngle,
      _arcSweepAngle,
      false,
      _domeTrackPaint,
    );
    if (runState.shieldRatio > 0) {
      final shieldSweep = _arcSweepAngle * runState.shieldRatio;
      canvas.drawArc(
        _domeOuterRect,
        _arcStartAngle,
        shieldSweep,
        false,
        _shieldArcGlowPaint,
      );
      canvas.drawArc(
        _domeOuterRect,
        _arcStartAngle,
        shieldSweep,
        false,
        _shieldArcPaint,
      );
    }

    // Curved Hull HP bar slightly inset beneath the shield arc.
    canvas.drawArc(
      _domeHpRect,
      _arcStartAngle,
      _arcSweepAngle,
      false,
      _domeTrackPaint,
    );
    if (runState.hpRatio > 0) {
      _hpArcPaint.color = _hpColorForRatio(runState.hpRatio);
      canvas.drawArc(
        _domeHpRect,
        _arcStartAngle,
        _arcSweepAngle * runState.hpRatio,
        false,
        _hpArcPaint,
      );
    }

    if (_damageFlashTimer > 0) {
      final alpha = (_damageFlashTimer / 0.25).clamp(0.0, 1.0);
      _damageRimPaint.color = Color.fromRGBO(255, 107, 129, alpha);
      canvas.drawArc(
        _domeOuterRect,
        _arcStartAngle,
        _arcSweepAngle,
        false,
        _damageRimPaint,
      );
    }

    // Central Guardian Reactor hub.
    const guardianOffset = Offset(
      ArenaConstants.guardianX,
      ArenaConstants.guardianY,
    );
    canvas.drawCircle(guardianOffset, 26.0, _hubGlowPaint);
    canvas.drawCircle(guardianOffset, 20.0, _mountFillPaint);
    canvas.drawCircle(guardianOffset, 20.0, _hubRingPaint);

    // Active Fusion Tether Links (===) along the dome turret arc.
    _renderFusionTethers(canvas);

    // 4 Positional turret mounts (T1/T4 flanks, T2/T3 inner).
    for (var i = 0; i < _turretMountPositions.length; i++) {
      final pos = _turretMountPositions[i];
      final offset = Offset(pos.x, pos.y);
      _drawOctagonSocket(canvas, offset, 15.0);
      final label = _slotLabels[i];
      label.paint(
        canvas,
        Offset(offset.dx - label.width / 2, offset.dy - label.height / 2),
      );
    }

    canvas.restore();
  }

  void _renderDangerLine(Canvas canvas) {
    final pulseAlpha = 0.25 + 0.15 * math.sin(_pulseTime * 3.2);
    _dangerLinePaint.color = Color.fromRGBO(255, 84, 112, pulseAlpha);
    _dangerGlowPaint.color = Color.fromRGBO(255, 84, 112, pulseAlpha * 0.45);

    const y = ArenaConstants.dangerLineY;
    const dashWidth = 14.0;
    const gapWidth = 10.0;
    for (
      double x = 14.0;
      x < ArenaConstants.worldWidth - 14.0;
      x += dashWidth + gapWidth
    ) {
      final endX = math.min(x + dashWidth, ArenaConstants.worldWidth - 14.0);
      final p1 = Offset(x, y);
      final p2 = Offset(endX, y);
      canvas.drawLine(p1, p2, _dangerGlowPaint);
      canvas.drawLine(p1, p2, _dangerLinePaint);
    }

    _dangerLabelPainter.paint(
      canvas,
      Offset(16.0, y - _dangerLabelPainter.height - 3.0),
    );
  }

  void _drawOctagonSocket(Canvas canvas, Offset center, double radius) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final theta = (i * math.pi / 4) + (math.pi / 8);
      final px = center.dx + radius * math.cos(theta);
      final py = center.dy + radius * math.sin(theta);
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
    canvas.drawPath(path, _mountFillPaint);
    canvas.drawPath(path, _mountRingPaint);
  }

  Color _hpColorForRatio(double ratio) {
    if (ratio >= 0.55) {
      return const Color(0xFF34D399);
    }
    if (ratio >= 0.25) {
      return const Color(0xFFFBBF24);
    }
    return const Color(0xFFFB7185);
  }

  void _renderFusionTethers(Canvas canvas) {
    final links = game.activeFusionSlotLinks;
    if (links.isEmpty) {
      return;
    }

    final pulse = 0.60 + 0.35 * math.sin(_pulseTime * 5.0);
    for (final link in links) {
      final angleA = ArenaConstants.turretSlotAngles[link.slotA];
      final angleB = ArenaConstants.turretSlotAngles[link.slotB];
      final startAngle = -math.pi / 2 + math.min(angleA, angleB);
      final sweepAngle = (angleB - angleA).abs();
      final color = Color.lerp(
        AegisHiveGame.colorForElement(link.elementA),
        AegisHiveGame.colorForElement(link.elementB),
        0.5,
      )!;

      _tetherGlowPaint.color = color.withValues(alpha: pulse * 0.45);
      _tetherRailPaint.color = const Color(0xFFFFE58F).withValues(alpha: pulse);

      final midRect = Rect.fromCircle(
        center: _domeCenter,
        radius: ArenaConstants.turretMountRadius,
      );
      canvas.drawArc(midRect, startAngle, sweepAngle, false, _tetherGlowPaint);

      for (final offset in const <double>[-4.0, 0.0, 4.0]) {
        final railRect = Rect.fromCircle(
          center: _domeCenter,
          radius: ArenaConstants.turretMountRadius + offset,
        );
        canvas.drawArc(
          railRect,
          startAngle,
          sweepAngle,
          false,
          _tetherRailPaint,
        );
      }
    }
  }
}
