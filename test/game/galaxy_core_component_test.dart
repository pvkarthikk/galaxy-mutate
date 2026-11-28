import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/game/components/galaxy_core_component.dart';

void main() {
  group('GalaxyCoreComponent', () {
    testWithFlameGame('mounts with default properties and expected size', (
      game,
    ) async {
      final component = GalaxyCoreComponent();
      await game.ensureAdd(component);

      expect(component.isMounted, isTrue);
      expect(component.anchor, equals(Anchor.center));
      expect(component.coreRadius, equals(48.0));
      expect(component.rotationSpeed, equals(0.75));
      expect(component.size, equals(Vector2.all(144.0)));
    });

    testWithFlameGame('rotates by default rotationSpeed when updated', (
      game,
    ) async {
      final component = GalaxyCoreComponent();
      await game.ensureAdd(component);

      game.update(1.0);

      expect(component.angle, closeTo(0.75, 1e-6));
    });

    testWithFlameGame('rotates using custom rotationSpeed', (game) async {
      final component = GalaxyCoreComponent(rotationSpeed: 2.0);
      await game.ensureAdd(component);

      game.update(0.25);

      expect(component.angle, closeTo(0.5, 1e-6));
    });
  });
}
