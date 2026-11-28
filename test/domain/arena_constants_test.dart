import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/arena_constants.dart';

void main() {
  group('ArenaConstants', () {
    test('defines fixed 450x800 9:16 portrait dimensions', () {
      expect(ArenaConstants.worldWidth, equals(450.0));
      expect(ArenaConstants.worldHeight, equals(800.0));
      expect(
        ArenaConstants.worldWidth / ArenaConstants.worldHeight,
        closeTo(9 / 16, 1e-9),
      );
    });

    test('derives center, dome apex, and turret slot symmetry accurately', () {
      expect(ArenaConstants.centerX, equals(225.0));
      expect(ArenaConstants.centerY, equals(400.0));
      expect(ArenaConstants.domeTopY, equals(672.0));
      expect(
        ArenaConstants.distanceToDomeArc(
          ArenaConstants.centerX,
          ArenaConstants.domeTopY,
        ),
        closeTo(0.0, 1e-9),
      );
      expect(
        ArenaConstants.hasReachedDome(
          ArenaConstants.centerX,
          ArenaConstants.domeTopY - 5.0,
          10.0,
        ),
        isTrue,
      );
      expect(
        ArenaConstants.hasReachedDome(
          ArenaConstants.centerX,
          ArenaConstants.dangerLineY,
          10.0,
        ),
        isFalse,
      );

      final t1 = ArenaConstants.turretSlotPosition(0);
      final t2 = ArenaConstants.turretSlotPosition(1);
      final t3 = ArenaConstants.turretSlotPosition(2);
      final t4 = ArenaConstants.turretSlotPosition(3);

      expect(t1.x + t4.x, closeTo(ArenaConstants.worldWidth, 1e-6));
      expect(t2.x + t3.x, closeTo(ArenaConstants.worldWidth, 1e-6));
      expect(t1.y, closeTo(t4.y, 1e-6));
      expect(t2.y, closeTo(t3.y, 1e-6));
      expect(t1.y, greaterThan(t2.y));
      expect(t2.y, greaterThan(ArenaConstants.domeTopY));
    });
  });
}
