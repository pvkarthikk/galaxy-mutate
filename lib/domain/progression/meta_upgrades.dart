import '../weapons/weapon_id.dart';
import 'player_profile.dart';

/// Permanent hangar upgrades purchased with Scrap between runs.
enum PermanentUpgradeId {
  domeMaxHp,
  shieldRegen,
  guardianDamage,
  startingRerolls,
}

/// Equippable combat Chips purchased with Scrap (max 3 equipped per run).
enum ChipId {
  turretStart,
  bossKillHeal,
  reactionAmplifier,
  scrapMagnet,
  overchargeCapacitor,
  counterProtocol,
}

/// Mechanics-altering milestone perk unlocked at a specific upgrade level.
class UpgradeMilestoneSpec {
  /// Creates an [UpgradeMilestoneSpec].
  const UpgradeMilestoneSpec({
    required this.requiredLevel,
    required this.name,
    required this.effectSummary,
  });

  /// Upgrade level at which this perk activates.
  final int requiredLevel;

  /// Short perk title (e.g. `Twin-Link Salvo`).
  final String name;

  /// Concise description of the gameplay mechanic unlocked.
  final String effectSummary;
}

/// Static specification and cost curve for one permanent Scrap upgrade.
class PermanentUpgradeSpec {
  /// Creates a [PermanentUpgradeSpec].
  const PermanentUpgradeSpec({
    required this.id,
    required this.displayName,
    required this.description,
    required this.maxLevel,
    required this.baseCost,
    required this.costStep,
    required this.bonusPerLevel,
    this.milestones = const <UpgradeMilestoneSpec>[],
  });

  /// Upgrade identifier.
  final PermanentUpgradeId id;

  /// Human-readable title.
  final String displayName;

  /// Concise stat benefit description.
  final String description;

  /// Maximum purchasable upgrade level.
  final int maxLevel;

  /// Scrap cost at level 0 -> 1.
  final int baseCost;

  /// Linear cost increase per purchased level.
  final int costStep;

  /// Additive stat increase granted per upgrade level.
  final double bonusPerLevel;

  /// Mechanics-altering milestone perks unlocked at key rank thresholds.
  final List<UpgradeMilestoneSpec> milestones;

  /// Returns Scrap required to upgrade from [currentLevel] to `currentLevel + 1`,
  /// or `null` if already at [maxLevel].
  int? costForNextLevel(int currentLevel) {
    if (currentLevel < 0 || currentLevel >= maxLevel) {
      return null;
    }
    return baseCost + currentLevel * costStep;
  }

  /// Returns the milestone unlocked exactly at [level], or `null`.
  UpgradeMilestoneSpec? milestoneAtLevel(int level) {
    for (final m in milestones) {
      if (m.requiredLevel == level) {
        return m;
      }
    }
    return null;
  }

  /// Returns the next locked milestone above [currentLevel], or `null`.
  UpgradeMilestoneSpec? nextMilestoneAfter(int currentLevel) {
    for (final m in milestones) {
      if (m.requiredLevel > currentLevel) {
        return m;
      }
    }
    return null;
  }
}

/// Static specification for one equippable meta-progression Chip.
class ChipSpec {
  /// Creates a [ChipSpec].
  const ChipSpec({
    required this.id,
    required this.displayName,
    required this.shortTag,
    required this.description,
    required this.scrapCost,
  });

  /// Chip identifier.
  final ChipId id;

  /// Human-readable title.
  final String displayName;

  /// Short uppercase badge tag.
  final String shortTag;

  /// Tactical in-run effect summary.
  final String description;

  /// One-time Scrap unlock cost.
  final int scrapCost;
}

/// Catalog of permanent Scrap upgrades, equippable Chips, and starter weapons.
abstract final class MetaProgressionCatalog {
  /// Maximum number of Chips equipped simultaneously.
  static const int maxEquippedChips = 3;

  /// Blueprint cost to unlock one non-starter weapon.
  static const int weaponUnlockBlueprintCost = 2;

  /// 5 baseline weapons unlocked from Run 1 (1 per element).
  static const Set<WeaponId> starterWeapons = <WeaponId>{
    WeaponId.aeroShotgun,
    WeaponId.flamewheel,
    WeaponId.teslaCoil,
    WeaponId.prismLaser,
    WeaponId.gravityVortex,
  };

  /// All permanent Scrap upgrade specs with mechanics-altering milestones.
  static const List<PermanentUpgradeSpec> allUpgrades = <PermanentUpgradeSpec>[
    PermanentUpgradeSpec(
      id: PermanentUpgradeId.domeMaxHp,
      displayName: 'Dome Armor Plating',
      description: '+25 Max Dome HP per level.',
      maxLevel: 10,
      baseCost: 60,
      costStep: 45,
      bonusPerLevel: 25.0,
      milestones: <UpgradeMilestoneSpec>[
        UpgradeMilestoneSpec(
          requiredLevel: 3,
          name: 'Reactive Bulkhead',
          effectSummary:
              'Hull hits fire a knockback shockwave pushing close foes back.',
        ),
        UpgradeMilestoneSpec(
          requiredLevel: 6,
          name: 'Emergency Aegis',
          effectSummary:
              'Once per run at <=25% HP, restores full Shield & blasts foes.',
        ),
        UpgradeMilestoneSpec(
          requiredLevel: 10,
          name: 'Fortress Bastion',
          effectSummary:
              'Hull damage no longer drops your Kill-Streak Overclock tier.',
        ),
      ],
    ),
    PermanentUpgradeSpec(
      id: PermanentUpgradeId.shieldRegen,
      displayName: 'Shield Capacitors',
      description: '+2.0/s Shield regen & +10 Max Shield per level.',
      maxLevel: 10,
      baseCost: 65,
      costStep: 50,
      bonusPerLevel: 2.0,
      milestones: <UpgradeMilestoneSpec>[
        UpgradeMilestoneSpec(
          requiredLevel: 3,
          name: 'Shield Nova',
          effectSummary:
              'Shield break unleashes an EMP ring that shocks & pushes foes.',
        ),
        UpgradeMilestoneSpec(
          requiredLevel: 6,
          name: 'Full-Charge Overclock',
          effectSummary: '+20% Guardian fire rate while Shield is at 100%.',
        ),
        UpgradeMilestoneSpec(
          requiredLevel: 10,
          name: 'Arc Discharge',
          effectSummary: 'Recharging to full Shield zaps 3 nearest enemies with lightning.',
        ),
      ],
    ),
    PermanentUpgradeSpec(
      id: PermanentUpgradeId.guardianDamage,
      displayName: 'Guardian Core Amp',
      description: '+12% base Guardian damage per level.',
      maxLevel: 10,
      baseCost: 70,
      costStep: 55,
      bonusPerLevel: 0.12,
      milestones: <UpgradeMilestoneSpec>[
        UpgradeMilestoneSpec(
          requiredLevel: 3,
          name: 'Twin-Link Salvo',
          effectSummary: 'Every 5th Guardian shot fires twin parallel lances.',
        ),
        UpgradeMilestoneSpec(
          requiredLevel: 6,
          name: 'Catalyst Core',
          effectSummary:
              'Guardian shots always apply elemental status & +8% Crit.',
        ),
        UpgradeMilestoneSpec(
          requiredLevel: 10,
          name: 'Apex Execute',
          effectSummary: 'Executes non-boss enemies below 15% HP in a burst.',
        ),
      ],
    ),
    PermanentUpgradeSpec(
      id: PermanentUpgradeId.startingRerolls,
      displayName: 'Tactical Reroll Cache',
      description: '+1 starting card draft reroll per level.',
      maxLevel: 4,
      baseCost: 80,
      costStep: 80,
      bonusPerLevel: 1.0,
      milestones: <UpgradeMilestoneSpec>[
        UpgradeMilestoneSpec(
          requiredLevel: 2,
          name: 'Smart Reroll',
          effectSummary: 'Rerolling guarantees a Gold Fusion or Turret Upgrade if eligible.',
        ),
        UpgradeMilestoneSpec(
          requiredLevel: 4,
          name: 'Tactical Shielding',
          effectSummary:
              'Each draft reroll immediately restores +15 Fortress Shield.',
        ),
      ],
    ),
  ];

  /// All 6 equippable tactical Chips.
  static const List<ChipSpec> allChips = <ChipSpec>[
    ChipSpec(
      id: ChipId.turretStart,
      displayName: 'Vanguard Mount',
      shortTag: 'START TURRET',
      description: 'Begin Wave 1 with an extra Lv.1 Aero-Shotgun in T2.',
      scrapCost: 120,
    ),
    ChipSpec(
      id: ChipId.bossKillHeal,
      displayName: 'Siphon Core',
      shortTag: 'BOSS HEAL',
      description: 'Defeating Mini-Bosses restores +25% HP & full Shield.',
      scrapCost: 140,
    ),
    ChipSpec(
      id: ChipId.reactionAmplifier,
      displayName: 'Catalyst Matrix',
      shortTag: 'REACTION +SPREAD',
      description:
          '+15% Element Reaction damage & reaction kills spread status tags.',
      scrapCost: 150,
    ),
    ChipSpec(
      id: ChipId.scrapMagnet,
      displayName: 'Salvage Drone',
      shortTag: '+25% SCRAP',
      description: 'Gain +25% Scrap from defeated enemies & Vanguard bounties.',
      scrapCost: 130,
    ),
    ChipSpec(
      id: ChipId.overchargeCapacitor,
      displayName: 'Overcharge Cap',
      shortTag: '+25% ULT CDR',
      description: 'Ultimates recharge 25% faster.',
      scrapCost: 160,
    ),
    ChipSpec(
      id: ChipId.counterProtocol,
      displayName: 'Adaptive Core',
      shortTag: 'WEAKNESS +CDR',
      description: '+15% Hive weakness damage & weakness kills shave 0.4s off Ultimates.',
      scrapCost: 180,
    ),
  ];

  static final Map<PermanentUpgradeId, PermanentUpgradeSpec> _upgradeById =
      Map<PermanentUpgradeId, PermanentUpgradeSpec>.unmodifiable(
        <PermanentUpgradeId, PermanentUpgradeSpec>{
          for (final spec in allUpgrades) spec.id: spec,
        },
      );

  static final Map<ChipId, ChipSpec> _chipById =
      Map<ChipId, ChipSpec>.unmodifiable(<ChipId, ChipSpec>{
        for (final spec in allChips) spec.id: spec,
      });

  /// Returns spec for permanent upgrade [id].
  static PermanentUpgradeSpec upgradeSpec(PermanentUpgradeId id) =>
      _upgradeById[id]!;

  /// Returns spec for equippable chip [id].
  static ChipSpec chipSpec(ChipId id) => _chipById[id]!;

  /// Whether [weaponId] is unlocked by default on a fresh save.
  static bool isStarterWeapon(WeaponId weaponId) =>
      starterWeapons.contains(weaponId);
}

/// Resolved per-run combat modifiers derived from upgrades, Chips, and God Mode.
class RunModifiers {
  /// Creates explicit [RunModifiers].
  const RunModifiers({
    required this.domeMaxHp,
    required this.domeMaxShield,
    required this.shieldRegenPerSecond,
    required this.baseGuardianDamageMultiplier,
    required this.startingRerolls,
    required this.infiniteRerolls,
    required this.hasTurretStartChip,
    required this.hasBossKillHealChip,
    required this.reactionDamageMultiplier,
    required this.scrapEarnedMultiplier,
    required this.ultimateChargeRateMultiplier,
    required this.counterWeaknessBonusMultiplier,
    required this.unlockedWeapons,
    this.starterTurretWeapon = WeaponId.aeroShotgun,
    this.hasReactiveBulkhead = false,
    this.hasEmergencyAegis = false,
    this.hasFortressBastion = false,
    this.hasShieldNova = false,
    this.hasFullShieldOverclock = false,
    this.hasShieldArcDischarge = false,
    this.hasGuardianTwinSalvo = false,
    this.hasGuardianCatalyst = false,
    this.hasGuardianExecute = false,
    this.hasSmartReroll = false,
    this.hasRerollShieldRestore = false,
    this.hasReactionSpreadChip = false,
    this.hasWeaknessUltCdrChip = false,
  });

  /// Phase 1–5 baseline run configuration allowing all 10 weapons.
  const RunModifiers.defaults()
    : domeMaxHp = 100.0,
      domeMaxShield = 50.0,
      shieldRegenPerSecond = 6.0,
      baseGuardianDamageMultiplier = 1.0,
      startingRerolls = 2,
      infiniteRerolls = false,
      hasTurretStartChip = false,
      hasBossKillHealChip = false,
      reactionDamageMultiplier = 1.0,
      scrapEarnedMultiplier = 1.0,
      ultimateChargeRateMultiplier = 1.0,
      counterWeaknessBonusMultiplier = 1.0,
      unlockedWeapons = null,
      starterTurretWeapon = WeaponId.aeroShotgun,
      hasReactiveBulkhead = false,
      hasEmergencyAegis = false,
      hasFortressBastion = false,
      hasShieldNova = false,
      hasFullShieldOverclock = false,
      hasShieldArcDischarge = false,
      hasGuardianTwinSalvo = false,
      hasGuardianCatalyst = false,
      hasGuardianExecute = false,
      hasSmartReroll = false,
      hasRerollShieldRestore = false,
      hasReactionSpreadChip = false,
      hasWeaknessUltCdrChip = false;

  /// Resolves combat modifiers from a persisted or sandbox [PlayerProfile].
  factory RunModifiers.fromProfile(
    PlayerProfile profile, {
    bool infiniteRerolls = false,
  }) {
    final hpLv = profile.upgradeLevel(PermanentUpgradeId.domeMaxHp);
    final shieldLv = profile.upgradeLevel(PermanentUpgradeId.shieldRegen);
    final damageLv = profile.upgradeLevel(PermanentUpgradeId.guardianDamage);
    final rerollLv = profile.upgradeLevel(PermanentUpgradeId.startingRerolls);
    final equipped = profile.equippedChips.toSet();

    return RunModifiers(
      domeMaxHp:
          100.0 +
          hpLv *
              MetaProgressionCatalog.upgradeSpec(PermanentUpgradeId.domeMaxHp)
                  .bonusPerLevel,
      domeMaxShield: 50.0 + shieldLv * 10.0,
      shieldRegenPerSecond:
          6.0 +
          shieldLv *
              MetaProgressionCatalog.upgradeSpec(PermanentUpgradeId.shieldRegen)
                  .bonusPerLevel,
      baseGuardianDamageMultiplier:
          1.0 +
          damageLv *
              MetaProgressionCatalog.upgradeSpec(
                PermanentUpgradeId.guardianDamage,
              ).bonusPerLevel,
      startingRerolls: 2 + rerollLv,
      infiniteRerolls: infiniteRerolls,
      hasTurretStartChip: equipped.contains(ChipId.turretStart),
      hasBossKillHealChip: equipped.contains(ChipId.bossKillHeal),
      reactionDamageMultiplier: equipped.contains(ChipId.reactionAmplifier)
          ? 1.15
          : 1.0,
      scrapEarnedMultiplier: equipped.contains(ChipId.scrapMagnet) ? 1.25 : 1.0,
      ultimateChargeRateMultiplier:
          equipped.contains(ChipId.overchargeCapacitor) ? 1.25 : 1.0,
      counterWeaknessBonusMultiplier: equipped.contains(ChipId.counterProtocol)
          ? 1.15
          : 1.0,
      unlockedWeapons: Set<WeaponId>.unmodifiable(profile.unlockedWeapons),
      hasReactiveBulkhead: hpLv >= 3,
      hasEmergencyAegis: hpLv >= 6,
      hasFortressBastion: hpLv >= 10,
      hasShieldNova: shieldLv >= 3,
      hasFullShieldOverclock: shieldLv >= 6,
      hasShieldArcDischarge: shieldLv >= 10,
      hasGuardianTwinSalvo: damageLv >= 3,
      hasGuardianCatalyst: damageLv >= 6,
      hasGuardianExecute: damageLv >= 10,
      hasSmartReroll: rerollLv >= 2,
      hasRerollShieldRestore: rerollLv >= 4,
      hasReactionSpreadChip: equipped.contains(ChipId.reactionAmplifier),
      hasWeaknessUltCdrChip: equipped.contains(ChipId.counterProtocol),
    );
  }

  /// Initial & maximum Fortress Dome hull HP.
  final double domeMaxHp;

  /// Initial & maximum Fortress Dome energy shield.
  final double domeMaxShield;

  /// Shield points regenerated per second after damage delay.
  final double shieldRegenPerSecond;

  /// Starting Guardian damage multiplier.
  final double baseGuardianDamageMultiplier;

  /// Free card draft rerolls granted at Wave 1.
  final int startingRerolls;

  /// Whether card draft rerolls are unlimited (God Mode).
  final bool infiniteRerolls;

  /// Whether Wave 1 mounts a free starter turret in T2.
  final bool hasTurretStartChip;

  /// Whether Mini-Boss / Stage Boss defeats restore Dome HP & Shield.
  final bool hasBossKillHealChip;

  /// Scalar applied to Layer-1 Element Reaction damage.
  final double reactionDamageMultiplier;

  /// Scalar applied to Scrap looted from defeated enemies.
  final double scrapEarnedMultiplier;

  /// Scalar applied to Ultimate cooldown recovery speed.
  final double ultimateChargeRateMultiplier;

  /// Scalar applied when hitting an active mutation weakness element.
  final double counterWeaknessBonusMultiplier;

  /// Unlocked turret weapons available for Card Draft, or `null` for all.
  final Set<WeaponId>? unlockedWeapons;

  /// Weapon mounted in T2 when [hasTurretStartChip] is `true`.
  final WeaponId starterTurretWeapon;

  /// Dome Armor Lv.3: hull hits emit a defensive knockback shockwave.
  final bool hasReactiveBulkhead;

  /// Dome Armor Lv.6: once/run at <=25% HP, restores full Shield + blast.
  final bool hasEmergencyAegis;

  /// Dome Armor Lv.10: hull hits do not drop Kill-Streak Overclock tier.
  final bool hasFortressBastion;

  /// Shield Capacitors Lv.3: shield break emits an EMP shockwave ring.
  final bool hasShieldNova;

  /// Shield Capacitors Lv.6: +20% Guardian fire rate while shield is 100%.
  final bool hasFullShieldOverclock;

  /// Shield Capacitors Lv.10: reaching 100% shield arcs lightning at 3 foes.
  final bool hasShieldArcDischarge;

  /// Guardian Core Lv.3: every 5th shot fires twin parallel lances.
  final bool hasGuardianTwinSalvo;

  /// Guardian Core Lv.6: Guardian always applies elemental status & +8% crit.
  final bool hasGuardianCatalyst;

  /// Guardian Core Lv.10: executes non-bosses below 15% HP.
  final bool hasGuardianExecute;

  /// Reroll Cache Lv.2: rerolls guarantee an upgrade/fusion card when eligible.
  final bool hasSmartReroll;

  /// Reroll Cache Lv.4: rerolling restores +15 Fortress Shield.
  final bool hasRerollShieldRestore;

  /// Catalyst Matrix chip: reaction kills spread status tags to nearby foes.
  final bool hasReactionSpreadChip;

  /// Adaptive Core chip: weakness kills shave 0.4s off Ultimate cooldowns.
  final bool hasWeaknessUltCdrChip;
}
