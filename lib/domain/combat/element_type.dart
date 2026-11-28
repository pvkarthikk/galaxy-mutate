/// Five core elemental weapon categories in the Aegis Hive arsenal.
enum ElementType {
  kinetic('Kinetic'),
  thermal('Thermal'),
  electric('Electric'),
  energy('Energy'),
  swarmControl('Swarm/Control');

  const ElementType(this.displayName);

  /// Human-readable label shown in HUD chips and tooltips.
  final String displayName;
}
