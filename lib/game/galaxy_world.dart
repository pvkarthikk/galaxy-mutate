import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import 'components/galaxy_core_component.dart';

/// Root Flame world containing the base Galaxy Mutate scene.
class GalaxyWorld extends World {
  /// Rotating central galaxy core component.
  late final GalaxyCoreComponent core;

  /// Title banner displayed beneath the galaxy core.
  late final TextComponent title;

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    core = GalaxyCoreComponent(position: Vector2(0, -40));
    title = TextComponent(
      text: 'GALAXY MUTATE',
      anchor: Anchor.center,
      position: Vector2(0, 76),
      textRenderer: TextPaint(
        style: const TextStyle(
          color: Color(0xFFE6F1FF),
          fontSize: 28,
          fontWeight: FontWeight.bold,
          letterSpacing: 4,
        ),
      ),
    );
    final subtitle = TextComponent(
      text: 'Flutter + Flame Engine',
      anchor: Anchor.center,
      position: Vector2(0, 112),
      textRenderer: TextPaint(
        style: const TextStyle(
          color: Color(0xFF7B93B8),
          fontSize: 14,
          letterSpacing: 1.5,
        ),
      ),
    );

    await addAll([core, title, subtitle]);
  }
}
