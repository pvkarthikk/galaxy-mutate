/// Immutable balance definition for one planetary defense stage (`1..15`).
class StageDefinition {
  /// Creates a [StageDefinition].
  const StageDefinition({
    required this.stageNumber,
    required this.name,
    required this.sectorTag,
    required this.tacticalNote,
    required this.hpMultiplier,
    required this.damageMultiplier,
    required this.scrapMultiplier,
    required this.clearBonusScrap,
    required this.clearBonusBlueprints,
  });

  /// 1-based stage index (`1..15`).
  final int stageNumber;

  /// Human-readable theater name.
  final String name;

  /// Compact sector badge (`'S-01'`..`'S-15'`).
  final String sectorTag;

  /// Brief tactical summary shown in Stage Select & Debrief.
  final String tacticalNote;

  /// Multiplicative baseline enemy HP scaling for this stage.
  final double hpMultiplier;

  /// Multiplicative enemy dome-damage scaling for this stage.
  final double damageMultiplier;

  /// Multiplicative Scrap drop multiplier for enemies on this stage.
  final double scrapMultiplier;

  /// One-time/per-victory bonus Scrap awarded on Stage Clear.
  final int clearBonusScrap;

  /// Bonus Blueprints awarded on Stage Clear.
  final int clearBonusBlueprints;
}

/// Catalog of all 15 handcrafted/scaled stages tuned for a 0–2 run curve.
abstract final class StageCatalog {
  /// Total stages in the campaign.
  static const int totalStages = 15;

  /// Complete ordered catalog of Stages 1–15.
  static const List<StageDefinition> all = <StageDefinition>[
    StageDefinition(
      stageNumber: 1,
      name: 'Orbital Relay',
      sectorTag: 'S-01',
      tacticalNote: 'Scout swarmers testing perimeter shields.',
      hpMultiplier: 1.00,
      damageMultiplier: 1.00,
      scrapMultiplier: 1.00,
      clearBonusScrap: 60,
      clearBonusBlueprints: 2,
    ),
    StageDefinition(
      stageNumber: 2,
      name: 'Cinder Belt',
      sectorTag: 'S-02',
      tacticalNote: 'Flanking raiders press outer turret arcs.',
      hpMultiplier: 1.18,
      damageMultiplier: 1.06,
      scrapMultiplier: 1.15,
      clearBonusScrap: 80,
      clearBonusBlueprints: 2,
    ),
    StageDefinition(
      stageNumber: 3,
      name: 'Drift Array',
      sectorTag: 'S-03',
      tacticalNote: 'Heavier bruiser columns reward AoE reactions.',
      hpMultiplier: 1.38,
      damageMultiplier: 1.12,
      scrapMultiplier: 1.30,
      clearBonusScrap: 100,
      clearBonusBlueprints: 2,
    ),
    StageDefinition(
      stageNumber: 4,
      name: 'Ion Foundry',
      sectorTag: 'S-04',
      tacticalNote: 'Mixed element armor probes single-element builds.',
      hpMultiplier: 1.60,
      damageMultiplier: 1.18,
      scrapMultiplier: 1.45,
      clearBonusScrap: 120,
      clearBonusBlueprints: 2,
    ),
    StageDefinition(
      stageNumber: 5,
      name: 'Magnetar Gate',
      sectorTag: 'S-05',
      tacticalNote: 'Rapid vanguard spikes pressure dome recovery.',
      hpMultiplier: 1.85,
      damageMultiplier: 1.25,
      scrapMultiplier: 1.60,
      clearBonusScrap: 150,
      clearBonusBlueprints: 3,
    ),
    StageDefinition(
      stageNumber: 6,
      name: 'Helios Fracture',
      sectorTag: 'S-06',
      tacticalNote: 'Dense mid-wave clusters invite gravity pulls.',
      hpMultiplier: 2.12,
      damageMultiplier: 1.32,
      scrapMultiplier: 1.80,
      clearBonusScrap: 180,
      clearBonusBlueprints: 3,
    ),
    StageDefinition(
      stageNumber: 7,
      name: 'Cryo Shelf',
      sectorTag: 'S-07',
      tacticalNote: 'Thermal counter-builds shine against thick plating.',
      hpMultiplier: 2.40,
      damageMultiplier: 1.38,
      scrapMultiplier: 2.00,
      clearBonusScrap: 210,
      clearBonusBlueprints: 3,
    ),
    StageDefinition(
      stageNumber: 8,
      name: 'Vesper Trench',
      sectorTag: 'S-08',
      tacticalNote: 'Late behavioral adaptations arrive at full cadence.',
      hpMultiplier: 2.70,
      damageMultiplier: 1.45,
      scrapMultiplier: 2.20,
      clearBonusScrap: 240,
      clearBonusBlueprints: 3,
    ),
    StageDefinition(
      stageNumber: 9,
      name: 'Prism Bastion',
      sectorTag: 'S-09',
      tacticalNote: 'Dual-fusion synergies carry sustain into Wave 15.',
      hpMultiplier: 3.02,
      damageMultiplier: 1.52,
      scrapMultiplier: 2.40,
      clearBonusScrap: 270,
      clearBonusBlueprints: 3,
    ),
    StageDefinition(
      stageNumber: 10,
      name: 'Singularity Core',
      sectorTag: 'S-10',
      tacticalNote: 'Relentless dreadnought hulls challenge raw DPS.',
      hpMultiplier: 3.36,
      damageMultiplier: 1.60,
      scrapMultiplier: 2.65,
      clearBonusScrap: 310,
      clearBonusBlueprints: 4,
    ),
    StageDefinition(
      stageNumber: 11,
      name: 'Nova Conduit',
      sectorTag: 'S-11',
      tacticalNote: 'Fast flanker surges punish unguarded flanks.',
      hpMultiplier: 3.72,
      damageMultiplier: 1.68,
      scrapMultiplier: 2.90,
      clearBonusScrap: 350,
      clearBonusBlueprints: 4,
    ),
    StageDefinition(
      stageNumber: 12,
      name: 'Null Horizon',
      sectorTag: 'S-12',
      tacticalNote: 'High-resistance swarms demand counter-slot discipline.',
      hpMultiplier: 4.10,
      damageMultiplier: 1.76,
      scrapMultiplier: 3.15,
      clearBonusScrap: 390,
      clearBonusBlueprints: 4,
    ),
    StageDefinition(
      stageNumber: 13,
      name: 'Pulse Crucible',
      sectorTag: 'S-13',
      tacticalNote: 'Sustained orbital assaults test chip loadouts.',
      hpMultiplier: 4.50,
      damageMultiplier: 1.84,
      scrapMultiplier: 3.40,
      clearBonusScrap: 430,
      clearBonusBlueprints: 4,
    ),
    StageDefinition(
      stageNumber: 14,
      name: 'Zenith Spire',
      sectorTag: 'S-14',
      tacticalNote: 'Pre-omega hive offensive with armored elites.',
      hpMultiplier: 4.92,
      damageMultiplier: 1.92,
      scrapMultiplier: 3.70,
      clearBonusScrap: 480,
      clearBonusBlueprints: 4,
    ),
    StageDefinition(
      stageNumber: 15,
      name: 'Aegis Core Omega',
      sectorTag: 'S-15',
      tacticalNote: 'Final Hive Overlord siege. Full fusion mastery advised.',
      hpMultiplier: 5.40,
      damageMultiplier: 2.00,
      scrapMultiplier: 4.00,
      clearBonusScrap: 550,
      clearBonusBlueprints: 5,
    ),
  ];

  /// Returns the [StageDefinition] for [stageNumber], clamped to `1..15`.
  static StageDefinition stageFor(int stageNumber) {
    final index = (stageNumber.clamp(1, totalStages)) - 1;
    return all[index];
  }
}
