/// Fixed logical coordinate constants for the 9:16 Aegis Hive arena.
abstract final class ArenaConstants {
  /// Logical width of the fixed-resolution battlefield.
  static const double worldWidth = 450.0;

  /// Logical height of the fixed-resolution battlefield.
  static const double worldHeight = 800.0;

  /// Horizontal center of the logical arena.
  static const double centerX = worldWidth / 2;

  /// Vertical center of the logical arena.
  static const double centerY = worldHeight / 2;

  /// Bottom fraction of the arena reserved for the Fortress Dome arc.
  static const double domeHeightFraction = 0.16;

  /// Y-coordinate marking the top boundary of the Fortress Dome zone.
  static const double domeTopY = worldHeight * (1.0 - domeHeightFraction);

  /// Spacing between procedural space-grid lines in logical units.
  static const double gridCellSize = 45.0;
}
