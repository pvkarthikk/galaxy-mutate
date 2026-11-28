import '../combat/element_type.dart';
import '../weapons/weapon_id.dart';

/// Axis-1 Damage Mutations countering the player's dominant element.
enum DamageMutationId {
  carapaceArmor,
  ablativeFrost,
  groundedShell,
  refractiveAura,
  phaseMass,
}

/// Axis-2 Behavioral Mutations triggered mid-run from live playstyle telemetry.
enum BehavioralMutationId {
  voidBlinkers,
  empDisruptors,
  cloakedStalkers,
  acidSpitters,
}

/// Definition of a single Axis-1 Damage Mutation with its mandatory weakness
/// and physical trade-off.
class DamageMutationSpec {
  /// Creates a [DamageMutationSpec].
  const DamageMutationSpec({
    required this.id,
    required this.displayName,
    required this.resistsElement,
    required this.weaknessElement,
    required this.tradeOffSummary,
    this.speedMultiplier = 1.0,
    this.pullMultiplier = 1.0,
    this.knockbackMultiplier = 1.0,
  });

  /// Mutation identifier.
  final DamageMutationId id;

  /// Human-readable mutation title.
  final String displayName;

  /// Element resisted by this mutation.
  final ElementType resistsElement;

  /// Built-in weakness element dealing bonus damage against this mutation.
  final ElementType weaknessElement;

  /// Summary of the physical trade-off included with the armor.
  final String tradeOffSummary;

  /// Enemy movement speed multiplier (`< 1.0` slows enemies down).
  final double speedMultiplier;

  /// Multiplier applied to vortex pull forces (`> 1.0` pulls harder).
  final double pullMultiplier;

  /// Multiplier applied to knockback distance (`> 1.0` knocks farther).
  final double knockbackMultiplier;
}

/// Definition of a single Axis-2 Playstyle-Unique Behavioral Mutation.
class BehavioralMutationSpec {
  /// Creates a [BehavioralMutationSpec].
  const BehavioralMutationSpec({
    required this.id,
    required this.displayName,
    required this.behaviorSummary,
    required this.triggerConditionSummary,
    required this.counterElement,
    required this.counterWeapons,
    required this.counterSummary,
  });

  /// Behavioral mutation identifier.
  final BehavioralMutationId id;

  /// Display title.
  final String displayName;

  /// In-combat behavioral adaptation description.
  final String behaviorSummary;

  /// Telemetry condition that triggered this mutation.
  final String triggerConditionSummary;

  /// Primary elemental counter offered by anti-RNG Card Drafts.
  final ElementType counterElement;

  /// Specific weapon counters that neutralize or exploit this behavior.
  final List<WeaponId> counterWeapons;

  /// Concise player-facing counter hint.
  final String counterSummary;
}

/// Catalog of all 5 Damage Mutations and 4 Behavioral Mutations.
abstract final class MutationCatalog {
  /// All 5 Axis-1 Damage Mutations.
  static const List<DamageMutationSpec> allDamageMutations =
      <DamageMutationSpec>[
        DamageMutationSpec(
          id: DamageMutationId.carapaceArmor,
          displayName: 'Carapace Armor',
          resistsElement: ElementType.kinetic,
          weaknessElement: ElementType.thermal,
          tradeOffSummary: '-12% movement speed; vulnerable to Thermal burn.',
          speedMultiplier: 0.88,
        ),
        DamageMutationSpec(
          id: DamageMutationId.ablativeFrost,
          displayName: 'Ablative Frost',
          resistsElement: ElementType.thermal,
          weaknessElement: ElementType.electric,
          tradeOffSummary: 'Dampens Thermal heat; conducts Electric shock.',
        ),
        DamageMutationSpec(
          id: DamageMutationId.groundedShell,
          displayName: 'Grounded Shell',
          resistsElement: ElementType.electric,
          weaknessElement: ElementType.kinetic,
          tradeOffSummary: '+12% knockback taken from Kinetic impacts.',
          knockbackMultiplier: 1.12,
        ),
        DamageMutationSpec(
          id: DamageMutationId.refractiveAura,
          displayName: 'Refractive Aura',
          resistsElement: ElementType.energy,
          weaknessElement: ElementType.swarmControl,
          tradeOffSummary: '+25% pull vulnerability to Swarm/Control wells.',
          pullMultiplier: 1.25,
        ),
        DamageMutationSpec(
          id: DamageMutationId.phaseMass,
          displayName: 'Phase Mass',
          resistsElement: ElementType.swarmControl,
          weaknessElement: ElementType.energy,
          tradeOffSummary: 'Weak to focused Energy beams & critical hits.',
          pullMultiplier: 0.50,
        ),
      ];

  /// All 4 Axis-2 Behavioral Mutations.
  static const List<BehavioralMutationSpec>
  allBehavioralMutations = <BehavioralMutationSpec>[
    BehavioralMutationSpec(
      id: BehavioralMutationId.voidBlinkers,
      displayName: 'Void Blinkers',
      behaviorSummary: 'Blinks forward past the top 40% kill zone.',
      triggerConditionSummary: 'High top-40% kill dominance',
      counterElement: ElementType.kinetic,
      counterWeapons: <WeaponId>[WeaponId.aeroShotgun, WeaponId.gravityVortex],
      counterSummary: 'Knock back with Aero-Shotgun or snare with Vortex.',
    ),
    BehavioralMutationSpec(
      id: BehavioralMutationId.empDisruptors,
      displayName: 'EMP Disruptors',
      behaviorSummary: 'Periodically jams your highest-level turret for 4s.',
      triggerConditionSummary: 'Heavy single-weapon investment',
      counterElement: ElementType.electric,
      counterWeapons: <WeaponId>[WeaponId.teslaCoil, WeaponId.prismLaser],
      counterSummary: 'Diversify turrets and burst with Tesla/Prism.',
    ),
    BehavioralMutationSpec(
      id: BehavioralMutationId.cloakedStalkers,
      displayName: 'Cloaked Stalkers',
      behaviorSummary:
          'Enters untargetable stealth until revealed by AoE or Danger Line.',
      triggerConditionSummary: 'Low AoE/control coverage or heavy Focus use',
      counterElement: ElementType.swarmControl,
      counterWeapons: <WeaponId>[
        WeaponId.gravityVortex,
        WeaponId.flamewheel,
        WeaponId.prismLaser,
      ],
      counterSummary:
          'Reveal stealth using Gravity Vortex, Flamewheel, or Prism Laser.',
    ),
    BehavioralMutationSpec(
      id: BehavioralMutationId.acidSpitters,
      displayName: 'Acid Spitters',
      behaviorSummary:
          'Halts outside close range and suppresses dome shield regen.',
      triggerConditionSummary: 'Close-range defensive turtle pattern',
      counterElement: ElementType.energy,
      counterWeapons: <WeaponId>[
        WeaponId.hyperRailgun,
        WeaponId.focusBeam,
        WeaponId.stormSpire,
      ],
      counterSummary:
          'Snipe backline spitters with Railgun, Focus Beam, or Storm Spire.',
    ),
  ];

  static final Map<DamageMutationId, DamageMutationSpec> _damageById =
      Map<DamageMutationId, DamageMutationSpec>.unmodifiable(
        <DamageMutationId, DamageMutationSpec>{
          for (final spec in allDamageMutations) spec.id: spec,
        },
      );

  static final Map<ElementType, DamageMutationSpec> _damageByResisted =
      Map<ElementType, DamageMutationSpec>.unmodifiable(
        <ElementType, DamageMutationSpec>{
          for (final spec in allDamageMutations) spec.resistsElement: spec,
        },
      );

  static final Map<BehavioralMutationId, BehavioralMutationSpec>
  _behavioralById =
      Map<BehavioralMutationId, BehavioralMutationSpec>.unmodifiable(
        <BehavioralMutationId, BehavioralMutationSpec>{
          for (final spec in allBehavioralMutations) spec.id: spec,
        },
      );

  /// Looks up a [DamageMutationSpec] by [id].
  static DamageMutationSpec damageSpec(DamageMutationId id) => _damageById[id]!;

  /// Looks up the Axis-1 mutation countering [element].
  static DamageMutationSpec damageMutationForElement(ElementType element) =>
      _damageByResisted[element]!;

  /// Looks up a [BehavioralMutationSpec] by [id].
  static BehavioralMutationSpec behavioralSpec(BehavioralMutationId id) =>
      _behavioralById[id]!;
}
