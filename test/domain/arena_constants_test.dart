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

    test('derives center and dome boundary accurately', () {
      expect(ArenaConstants.centerX, equals(225.0));
      expect(ArenaConstants.centerY, equals(400.0));
      expect(ArenaConstants.domeTopY, equals(672.0));
    });
  });
}
