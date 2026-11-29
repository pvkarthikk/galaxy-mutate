import 'package:material_ui/material_ui.dart';

import '../../domain/combat/element_type.dart';
import '../../engine/aegis_hive_game.dart';

/// Returns a distinct vector glyph for [element] so damage types never rely
/// exclusively on color coding.
IconData iconForElement(ElementType element) {
  return switch (element) {
    ElementType.kinetic => Icons.track_changes,
    ElementType.thermal => Icons.local_fire_department_rounded,
    ElementType.electric => Icons.bolt_rounded,
    ElementType.energy => Icons.flare_rounded,
    ElementType.swarmControl => Icons.cyclone_rounded,
  };
}

/// Accessible elemental pill combining a distinct glyph, readable high-contrast
/// label, and elemental accent border.
class ElementBadge extends StatelessWidget {
  /// Creates an [ElementBadge] for [element].
  const ElementBadge({
    super.key,
    required this.element,
    this.uppercase = false,
    this.compact = false,
  });

  /// Elemental category displayed.
  final ElementType element;

  /// Whether to uppercase the full display name when [compact] is `false`.
  final bool uppercase;

  /// Whether to show [ElementType.shortTag] instead of [ElementType.displayName].
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = AegisHiveGame.colorForElement(element);
    final label = compact
        ? element.shortTag
        : (uppercase ? element.displayName.toUpperCase() : element.displayName);

    return Semantics(
      label: '${element.displayName} element',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.5),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(color: accent.withValues(alpha: 0.80)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(iconForElement(element), size: 12.0, color: accent),
            const SizedBox(width: 4.0),
            Text(
              label,
              style: TextStyle(
                color: const Color(0xFFF1F5F9),
                fontSize: compact ? 9.5 : 10.0,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
