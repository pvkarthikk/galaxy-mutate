import '../hive/hive_config.dart';
import '../weapons/weapon_id.dart';
import 'meta_upgrades.dart';

/// Deterministic daily seeded challenge configuration with curated starter
/// loadout, Hive difficulty rules, and combat mutators.
class DailyChallengeSpec {
  /// Creates a [DailyChallengeSpec].
  const DailyChallengeSpec({
    required this.dateKey,
    required this.seed,
    required this.title,
    required this.description,
    required this.stageNumber,
    required this.hiveConfig,
    required this.starterLoadout,
    this.reactionDamageMultiplier = 1.0,
    this.scrapBonusMultiplier = 1.25,
  });

  /// Canonical local calendar date key formatted `YYYY-MM-DD`.
  final String dateKey;

  /// Deterministic RNG seed `YYYYMMDD` shared by all players on [dateKey].
  final int seed;

  /// Curated challenge mutator title.
  final String title;

  /// Concise gameplay modifier summary shown on Hub & HUD.
  final String description;

  /// Campaign theater stage (`1..8`) used for wave & reward scaling.
  final int stageNumber;

  /// Hive evolution rule preset for this challenge.
  final HiveConfig hiveConfig;

  /// Pre-mounted dome turret loadout (`T1..T4`) equipped at Wave 1.
  final Map<int, ({WeaponId weaponId, int level})> starterLoadout;

  /// Extra multiplier applied to cross-element reaction damage.
  final double reactionDamageMultiplier;

  /// Extra multiplier applied to Scrap looted during the challenge.
  final double scrapBonusMultiplier;

  /// Applies challenge multipliers on top of [base] modifiers while unlocking
  /// all 10 weapons for draft experimentation during the daily run.
  RunModifiers applyTo(RunModifiers base) {
    return RunModifiers(
      domeMaxHp: base.domeMaxHp,
      domeMaxShield: base.domeMaxShield,
      shieldRegenPerSecond: base.shieldRegenPerSecond,
      baseGuardianDamageMultiplier: base.baseGuardianDamageMultiplier,
      startingRerolls: base.startingRerolls,
      infiniteRerolls: base.infiniteRerolls,
      hasTurretStartChip: base.hasTurretStartChip,
      hasBossKillHealChip: base.hasBossKillHealChip,
      reactionDamageMultiplier:
          base.reactionDamageMultiplier * reactionDamageMultiplier,
      scrapEarnedMultiplier: base.scrapEarnedMultiplier * scrapBonusMultiplier,
      ultimateChargeRateMultiplier: base.ultimateChargeRateMultiplier,
      counterWeaknessBonusMultiplier: base.counterWeaknessBonusMultiplier,
      unlockedWeapons: null,
      starterTurretWeapon: base.starterTurretWeapon,
    );
  }
}

/// Deterministic catalog generating one Daily Seeded Challenge per date.
abstract final class DailyChallengeCatalog {
  static const List<
    ({
      String title,
      String description,
      HiveConfig hiveConfig,
      Map<int, ({WeaponId weaponId, int level})> loadout,
      double reactionMult,
      double scrapMult,
    })
  >
  _rotations =
      <
        ({
          String title,
          String description,
          HiveConfig hiveConfig,
          Map<int, ({WeaponId weaponId, int level})> loadout,
          double reactionMult,
          double scrapMult,
        })
      >[
        (
          title: 'Volatile Resonance',
          description: '+35% Element Reaction damage • Lv.2 Aero-Shotgun + Flamewheel fused pair.',
          hiveConfig: HiveConfig.standard(),
          loadout: <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.aeroShotgun, level: 2),
            2: (weaponId: WeaponId.flamewheel, level: 2),
          },
          reactionMult: 1.35,
          scrapMult: 1.25,
        ),
        (
          title: 'Ruthless Swarm',
          description: 'Ruthless Hive cadence +40% Scrap • Lv.2 Hyper-Railgun + Tesla Coil.',
          hiveConfig: HiveConfig.ruthless(),
          loadout: <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.hyperRailgun, level: 2),
            2: (weaponId: WeaponId.teslaCoil, level: 2),
          },
          reactionMult: 1.15,
          scrapMult: 1.40,
        ),
        (
          title: 'Twin-Core Overdrive',
          description:
              '+25% Reaction surge & Scrap • Lv.2 Sky-Barrage + Prism Laser.',
          hiveConfig: HiveConfig.standard(),
          loadout: <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.skyBarrage, level: 2),
            2: (weaponId: WeaponId.prismLaser, level: 2),
          },
          reactionMult: 1.25,
          scrapMult: 1.25,
        ),
        (
          title: 'Apex Counterplay',
          description: 'Ruthless evolutions vs control • Lv.2 Focus Beam + Gravity Vortex.',
          hiveConfig: HiveConfig.ruthless(),
          loadout: <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.focusBeam, level: 2),
            2: (weaponId: WeaponId.gravityVortex, level: 2),
          },
          reactionMult: 1.20,
          scrapMult: 1.45,
        ),
        (
          title: 'Prism Storm',
          description:
              '+30% Element Reaction damage • Lv.2 Storm Spire + Prism Laser.',
          hiveConfig: HiveConfig.standard(),
          loadout: <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.stormSpire, level: 2),
            2: (weaponId: WeaponId.prismLaser, level: 2),
          },
          reactionMult: 1.30,
          scrapMult: 1.30,
        ),
        (
          title: 'Gravity Gauntlet',
          description: 'Mild evolutions & endless swarmers • Lv.2 Flamewheel + Hive Pod.',
          hiveConfig: HiveConfig.mild(),
          loadout: <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.flamewheel, level: 2),
            2: (weaponId: WeaponId.hivePod, level: 2),
          },
          reactionMult: 1.20,
          scrapMult: 1.20,
        ),
      ];

  /// Returns the deterministic [DailyChallengeSpec] for local calendar [date].
  static DailyChallengeSpec forDate(DateTime date) {
    final normalized = DateTime.utc(date.year, date.month, date.day);
    final epochDay = normalized.difference(DateTime.utc(2026, 1, 1)).inDays;
    final rotIndex =
        ((epochDay % _rotations.length) + _rotations.length) %
        _rotations.length;
    final stageNumber = 1 + (((epochDay % 8) + 8) % 8);
    final seed = date.year * 10000 + date.month * 100 + date.day;
    final dateKey =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';

    final entry = _rotations[rotIndex];
    return DailyChallengeSpec(
      dateKey: dateKey,
      seed: seed,
      title: entry.title,
      description: entry.description,
      stageNumber: stageNumber,
      hiveConfig: entry.hiveConfig,
      starterLoadout: entry.loadout,
      reactionDamageMultiplier: entry.reactionMult,
      scrapBonusMultiplier: entry.scrapMult,
    );
  }
}
