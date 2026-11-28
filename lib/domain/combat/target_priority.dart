/// Targeting priority modes selectable during combat.
enum TargetPriority {
  nearest('Nearest'),
  boss('Boss'),
  mutated('Mutated'),
  lowestHp('Low HP');

  const TargetPriority(this.displayName);

  /// Compact label rendered in the combat HUD.
  final String displayName;

  /// Returns the next [TargetPriority] in cyclical order.
  TargetPriority next() {
    final nextIndex = (index + 1) % TargetPriority.values.length;
    return TargetPriority.values[nextIndex];
  }
}
