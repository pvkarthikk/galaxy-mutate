/// Five core elemental weapon categories in the Aegis Hive arsenal.
enum ElementType {
  kinetic('Kinetic', 'KIN'),
  thermal('Thermal', 'THM'),
  electric('Electric', 'ELC'),
  energy('Energy', 'ENR'),
  swarmControl('Swarm/Control', 'SWM');

  const ElementType(this.displayName, this.shortTag);

  /// Human-readable label shown in HUD chips and tooltips.
  final String displayName;

  /// Compact 3-letter code paired with icons for non-color identification.
  final String shortTag;
}
