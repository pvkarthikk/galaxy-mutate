import 'dart:math' as math;

/// Fixed logical coordinate constants and arena geometry for Aegis Hive.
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

  /// Y-coordinate marking the apex boundary of the Fortress Dome zone.
  static const double domeTopY = worldHeight * (1.0 - domeHeightFraction);

  /// Spacing between procedural space-grid lines in logical units.
  static const double gridCellSize = 45.0;

  /// Minimum horizontal spawn coordinate inside the arena margins.
  static const double spawnMinX = 36.0;

  /// Maximum horizontal spawn coordinate inside the arena margins.
  static const double spawnMaxX = worldWidth - 36.0;

  /// Vertical spawn coordinate just above the top edge of the viewport.
  static const double spawnY = -24.0;

  /// Y-coordinate of the battlefield danger warning line above the dome.
  static const double dangerLineY = 580.0;

  /// Horizontal center of the Fortress Dome arc circle.
  static const double domeCenterX = centerX;

  /// Vertical center of the Fortress Dome arc circle (apex sits at [domeTopY]).
  static const double domeCenterY = 922.0;

  /// Radius of the Fortress Dome arc circle (`922 - 250 = 672 = domeTopY`).
  static const double domeRadius = 250.0;

  /// Horizontal coordinate of the central Guardian weapon core.
  static const double guardianX = centerX;

  /// Vertical coordinate of the central Guardian weapon core.
  static const double guardianY = 706.0;

  /// Radial distance from `(domeCenterX, domeCenterY)` to the 4 turret mounts.
  static const double turretMountRadius = 222.0;

  /// Angular offsets in radians from straight-up (`-pi / 2`) for T1..T4.
  static const List<double> turretSlotAngles = <double>[
    -0.68,
    -0.30,
    0.30,
    0.68,
  ];

  /// Computes the logical `(x, y)` coordinates for turret slot [index] (0..3).
  static ({double x, double y}) turretSlotPosition(int index) {
    RangeError.checkValueInInterval(
      index,
      0,
      turretSlotAngles.length - 1,
      'index',
    );
    final angle = turretSlotAngles[index];
    return (
      x: domeCenterX + turretMountRadius * math.sin(angle),
      y: domeCenterY - turretMountRadius * math.cos(angle),
    );
  }

  /// Signed radial distance from `(x, y)` to the outer edge of the dome arc.
  static double distanceToDomeArc(double x, double y) {
    final dx = x - domeCenterX;
    final dy = y - domeCenterY;
    return math.sqrt(dx * dx + dy * dy) - domeRadius;
  }

  /// Whether an entity of radius [entityRadius] at `(x, y)` has hit the dome.
  static bool hasReachedDome(double x, double y, double entityRadius) {
    return distanceToDomeArc(x, y) <= entityRadius ||
        y >= worldHeight - entityRadius;
  }
}
