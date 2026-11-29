import 'dart:math' as math;

import '../hive/hive_config.dart';
import '../synergy/fusion_models.dart';
import '../weapons/weapon_id.dart';
import 'meta_upgrades.dart';
import 'run_outcome.dart';
import 'stage_catalog.dart';

/// Immutable offline save profile capturing currencies, stage unlocks,
/// permanent Scrap upgrades, Chips, weapon blueprints, Hive config, and Codex.
class PlayerProfile {
  /// Creates a [PlayerProfile].
  PlayerProfile({
    this.schemaVersion = currentSchemaVersion,
    required this.scrap,
    required this.blueprints,
    required this.highestStageUnlocked,
    required Set<int> clearedStages,
    required this.selectedStage,
    required Map<PermanentUpgradeId, int> upgradeLevels,
    required Set<ChipId> unlockedChips,
    required List<ChipId> equippedChips,
    required Set<WeaponId> unlockedWeapons,
    required Set<WeaponPairKey> discoveredFusions,
    required this.hiveConfig,
    this.showFloatingCallouts = true,
    this.totalRunsPlayed = 0,
    this.totalVictories = 0,
  }) : clearedStages = Set<int>.unmodifiable(clearedStages),
       upgradeLevels = Map<PermanentUpgradeId, int>.unmodifiable(upgradeLevels),
       unlockedChips = Set<ChipId>.unmodifiable(unlockedChips),
       equippedChips = List<ChipId>.unmodifiable(equippedChips),
       unlockedWeapons = Set<WeaponId>.unmodifiable(unlockedWeapons),
       discoveredFusions = Set<WeaponPairKey>.unmodifiable(discoveredFusions);

  /// Current JSON save schema version.
  static const int currentSchemaVersion = 1;

  /// Fresh offline save profile for a new commander.
  factory PlayerProfile.initial() {
    return PlayerProfile(
      schemaVersion: currentSchemaVersion,
      scrap: 0,
      blueprints: 0,
      highestStageUnlocked: 1,
      clearedStages: const <int>{},
      selectedStage: 1,
      upgradeLevels: <PermanentUpgradeId, int>{
        for (final id in PermanentUpgradeId.values) id: 0,
      },
      unlockedChips: const <ChipId>{},
      equippedChips: const <ChipId>[],
      unlockedWeapons: Set<WeaponId>.from(
        MetaProgressionCatalog.starterWeapons,
      ),
      discoveredFusions: const <WeaponPairKey>{},
      hiveConfig: const HiveConfig.standard(),
      showFloatingCallouts: true,
      totalRunsPlayed: 0,
      totalVictories: 0,
    );
  }

  /// Ephemeral sandbox deep-clone with all 10 weapons, max stats, and all Chips.
  factory PlayerProfile.godModeSandbox(PlayerProfile source) {
    final maxUpgrades = <PermanentUpgradeId, int>{
      for (final id in PermanentUpgradeId.values)
        id: MetaProgressionCatalog.upgradeSpec(id).maxLevel,
    };
    final sandboxEquipped = source.equippedChips.isNotEmpty
        ? source.equippedChips
              .take(MetaProgressionCatalog.maxEquippedChips)
              .toList(growable: false)
        : const <ChipId>[
            ChipId.turretStart,
            ChipId.bossKillHeal,
            ChipId.reactionAmplifier,
          ];

    return PlayerProfile(
      schemaVersion: currentSchemaVersion,
      scrap: 999999,
      blueprints: 999,
      highestStageUnlocked: StageCatalog.totalStages,
      clearedStages: Set<int>.from(source.clearedStages),
      selectedStage: source.selectedStage,
      upgradeLevels: maxUpgrades,
      unlockedChips: Set<ChipId>.from(ChipId.values),
      equippedChips: sandboxEquipped,
      unlockedWeapons: Set<WeaponId>.from(WeaponId.values),
      discoveredFusions: Set<WeaponPairKey>.from(source.discoveredFusions),
      hiveConfig: source.hiveConfig,
      showFloatingCallouts: source.showFloatingCallouts,
      totalRunsPlayed: source.totalRunsPlayed,
      totalVictories: source.totalVictories,
    );
  }

  /// Deserializes a [PlayerProfile] safely, clamping/sanitizing corrupt fields.
  factory PlayerProfile.fromJson(Map<String, Object?> json) {
    final schema = (json['schemaVersion'] as num?)?.toInt() ?? 0;
    if (schema < 1) {
      throw const FormatException('Invalid schemaVersion');
    }

    final rawScrap = (json['scrap'] as num?)?.toInt() ?? 0;
    final rawBlueprints = (json['blueprints'] as num?)?.toInt() ?? 0;
    final highestStage = ((json['highestStageUnlocked'] as num?)?.toInt() ?? 1)
        .clamp(1, StageCatalog.totalStages);
    final selectedStage = ((json['selectedStage'] as num?)?.toInt() ?? 1).clamp(
      1,
      highestStage,
    );

    final cleared = <int>{};
    final rawCleared = json['clearedStages'];
    if (rawCleared is List<Object?>) {
      for (final entry in rawCleared) {
        if (entry is num) {
          final stageNum = entry.toInt();
          if (stageNum >= 1 && stageNum <= StageCatalog.totalStages) {
            cleared.add(stageNum);
          }
        }
      }
    }

    final upgrades = <PermanentUpgradeId, int>{
      for (final id in PermanentUpgradeId.values) id: 0,
    };
    final rawUpgrades = json['upgradeLevels'];
    if (rawUpgrades is Map<Object?, Object?>) {
      for (final id in PermanentUpgradeId.values) {
        final rawLv = rawUpgrades[id.name];
        if (rawLv is num) {
          final spec = MetaProgressionCatalog.upgradeSpec(id);
          upgrades[id] = rawLv.toInt().clamp(0, spec.maxLevel);
        }
      }
    }

    final unlockedChips = <ChipId>{};
    final rawUnlockedChips = json['unlockedChips'];
    if (rawUnlockedChips is List<Object?>) {
      for (final item in rawUnlockedChips) {
        if (item is String) {
          final match = _enumByName(ChipId.values, item);
          if (match != null) {
            unlockedChips.add(match);
          }
        }
      }
    }

    final equippedChips = <ChipId>[];
    final rawEquippedChips = json['equippedChips'];
    if (rawEquippedChips is List<Object?>) {
      for (final item in rawEquippedChips) {
        if (equippedChips.length >= MetaProgressionCatalog.maxEquippedChips) {
          break;
        }
        if (item is String) {
          final match = _enumByName(ChipId.values, item);
          if (match != null &&
              unlockedChips.contains(match) &&
              !equippedChips.contains(match)) {
            equippedChips.add(match);
          }
        }
      }
    }

    final unlockedWeapons = Set<WeaponId>.from(
      MetaProgressionCatalog.starterWeapons,
    );
    final rawUnlockedWeapons = json['unlockedWeapons'];
    if (rawUnlockedWeapons is List<Object?>) {
      for (final item in rawUnlockedWeapons) {
        if (item is String) {
          final match = _enumByName(WeaponId.values, item);
          if (match != null) {
            unlockedWeapons.add(match);
          }
        }
      }
    }

    final discovered = <WeaponPairKey>{};
    final rawFusions = json['discoveredFusions'];
    if (rawFusions is List<Object?>) {
      for (final item in rawFusions) {
        if (item is String) {
          final parsed = WeaponPairKey.tryParse(item);
          if (parsed != null) {
            discovered.add(parsed);
          }
        }
      }
    }

    final rawHive = json['hiveConfig'];
    final hiveConfig = rawHive is Map<Object?, Object?>
        ? HiveConfig.fromJson(<String, Object?>{
            for (final entry in rawHive.entries)
              if (entry.key is String) entry.key as String: entry.value,
          })
        : const HiveConfig.standard();

    return PlayerProfile(
      schemaVersion: currentSchemaVersion,
      scrap: math.max(0, rawScrap),
      blueprints: math.max(0, rawBlueprints),
      highestStageUnlocked: highestStage,
      clearedStages: cleared,
      selectedStage: selectedStage,
      upgradeLevels: upgrades,
      unlockedChips: unlockedChips,
      equippedChips: equippedChips,
      unlockedWeapons: unlockedWeapons,
      discoveredFusions: discovered,
      hiveConfig: hiveConfig,
      showFloatingCallouts: json['showFloatingCallouts'] as bool? ?? true,
      totalRunsPlayed: math.max(
        0,
        (json['totalRunsPlayed'] as num?)?.toInt() ?? 0,
      ),
      totalVictories: math.max(
        0,
        (json['totalVictories'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  /// Persistence schema format version.
  final int schemaVersion;

  /// Spendable Scrap currency earned from combat and stage clears.
  final int scrap;

  /// Weapon Blueprint currency earned from bosses and stage clears.
  final int blueprints;

  /// Highest unlocked campaign stage (`1..15`).
  final int highestStageUnlocked;

  /// Set of cleared stage numbers (`1..15`).
  final Set<int> clearedStages;

  /// Currently selected stage (`1..highestStageUnlocked`).
  final int selectedStage;

  /// Purchased levels for each permanent upgrade.
  final Map<PermanentUpgradeId, int> upgradeLevels;

  /// Chips unlocked via Scrap.
  final Set<ChipId> unlockedChips;

  /// Currently equipped Chips (max 3).
  final List<ChipId> equippedChips;

  /// Turret weapons unlocked for Card Draft rolling.
  final Set<WeaponId> unlockedWeapons;

  /// Persistent 10×10 Combo Codex discovered fusion pairs (`0..45`).
  final Set<WeaponPairKey> discoveredFusions;

  /// Player's configured 2-axis Hive difficulty settings.
  final HiveConfig hiveConfig;

  /// Whether floating combat damage/reaction callouts are shown in arena.
  final bool showFloatingCallouts;

  /// Lifetime completed/ended runs.
  final int totalRunsPlayed;

  /// Lifetime Stage Boss victories.
  final int totalVictories;

  /// Returns an independent deep clone with fresh collection instances.
  PlayerProfile deepCopy() {
    return PlayerProfile(
      schemaVersion: schemaVersion,
      scrap: scrap,
      blueprints: blueprints,
      highestStageUnlocked: highestStageUnlocked,
      clearedStages: Set<int>.from(clearedStages),
      selectedStage: selectedStage,
      upgradeLevels: Map<PermanentUpgradeId, int>.from(upgradeLevels),
      unlockedChips: Set<ChipId>.from(unlockedChips),
      equippedChips: List<ChipId>.from(equippedChips),
      unlockedWeapons: Set<WeaponId>.from(unlockedWeapons),
      discoveredFusions: Set<WeaponPairKey>.from(discoveredFusions),
      hiveConfig: HiveConfig.fromJson(hiveConfig.toJson()),
      showFloatingCallouts: showFloatingCallouts,
      totalRunsPlayed: totalRunsPlayed,
      totalVictories: totalVictories,
    );
  }

  /// Returns the current purchased level for permanent upgrade [id].
  int upgradeLevel(PermanentUpgradeId id) => upgradeLevels[id] ?? 0;

  /// Returns the Scrap cost of the next level of [id], or `null` when maxed.
  int? nextUpgradeCost(PermanentUpgradeId id) {
    return MetaProgressionCatalog.upgradeSpec(id)
        .costForNextLevel(upgradeLevel(id));
  }

  /// Whether the player can purchase one more level of [id].
  bool canAffordUpgrade(PermanentUpgradeId id) {
    final cost = nextUpgradeCost(id);
    return cost != null && scrap >= cost;
  }

  /// Purchases one level of [id] if not maxed and affordable.
  PlayerProfile purchaseUpgrade(PermanentUpgradeId id) {
    final cost = nextUpgradeCost(id);
    if (cost == null || scrap < cost) {
      return this;
    }
    final nextUpgrades = Map<PermanentUpgradeId, int>.from(upgradeLevels)
      ..[id] = upgradeLevel(id) + 1;
    return copyWith(scrap: scrap - cost, upgradeLevels: nextUpgrades);
  }

  /// Whether [id] can be unlocked with current Scrap.
  bool canAffordChip(ChipId id) {
    if (unlockedChips.contains(id)) {
      return false;
    }
    return scrap >= MetaProgressionCatalog.chipSpec(id).scrapCost;
  }

  /// Unlocks [id] and auto-equips it if fewer than 3 Chips are equipped.
  PlayerProfile unlockChip(ChipId id) {
    if (unlockedChips.contains(id)) {
      return this;
    }
    final cost = MetaProgressionCatalog.chipSpec(id).scrapCost;
    if (scrap < cost) {
      return this;
    }
    final nextUnlocked = Set<ChipId>.from(unlockedChips)..add(id);
    final nextEquipped = List<ChipId>.from(equippedChips);
    if (nextEquipped.length < MetaProgressionCatalog.maxEquippedChips) {
      nextEquipped.add(id);
    }
    return copyWith(
      scrap: scrap - cost,
      unlockedChips: nextUnlocked,
      equippedChips: nextEquipped,
    );
  }

  /// Equips or unequips an already unlocked Chip [id] (enforcing max 3).
  PlayerProfile toggleEquipChip(ChipId id) {
    if (!unlockedChips.contains(id)) {
      return this;
    }
    final nextEquipped = List<ChipId>.from(equippedChips);
    if (nextEquipped.contains(id)) {
      nextEquipped.remove(id);
      return copyWith(equippedChips: nextEquipped);
    }
    if (nextEquipped.length >= MetaProgressionCatalog.maxEquippedChips) {
      return this;
    }
    nextEquipped.add(id);
    return copyWith(equippedChips: nextEquipped);
  }

  /// Whether [weaponId] is locked and affordable via Blueprints.
  bool canUnlockWeapon(WeaponId weaponId) {
    return !unlockedWeapons.contains(weaponId) &&
        blueprints >= MetaProgressionCatalog.weaponUnlockBlueprintCost;
  }

  /// Spends [MetaProgressionCatalog.weaponUnlockBlueprintCost] to unlock
  /// [weaponId].
  PlayerProfile unlockWeapon(WeaponId weaponId) {
    if (!canUnlockWeapon(weaponId)) {
      return this;
    }
    final nextWeapons = Set<WeaponId>.from(unlockedWeapons)..add(weaponId);
    return copyWith(
      blueprints: blueprints - MetaProgressionCatalog.weaponUnlockBlueprintCost,
      unlockedWeapons: nextWeapons,
    );
  }

  /// Sets [selectedStage] within `1..highestStageUnlocked`.
  PlayerProfile selectStage(int stageNumber) {
    final clamped = stageNumber.clamp(1, highestStageUnlocked);
    return copyWith(selectedStage: clamped);
  }

  /// Updates persistent Hive evolution settings.
  PlayerProfile updateHiveConfig(HiveConfig nextConfig) {
    return copyWith(hiveConfig: nextConfig);
  }

  /// Merges [pairs] into [discoveredFusions].
  PlayerProfile mergeDiscoveredFusions(Iterable<WeaponPairKey> pairs) {
    final nextDiscovered = Set<WeaponPairKey>.from(discoveredFusions)
      ..addAll(pairs);
    if (nextDiscovered.length == discoveredFusions.length) {
      return this;
    }
    return copyWith(discoveredFusions: nextDiscovered);
  }

  /// Credits rewards, stage clears, and Codex discoveries from [outcome].
  ///
  /// Both victories and defeats preserve 100% of run Scrap, Blueprints, and
  /// discovered combos.
  PlayerProfile applyRunOutcome(RunOutcomeSummary outcome) {
    final nextCleared = Set<int>.from(clearedStages);
    var nextHighest = highestStageUnlocked;
    if (outcome.isVictory) {
      nextCleared.add(outcome.stageNumber);
      if (outcome.stageNumber >= highestStageUnlocked &&
          highestStageUnlocked < StageCatalog.totalStages) {
        nextHighest = math.min(
          StageCatalog.totalStages,
          outcome.stageNumber + 1,
        );
      }
    }

    final nextDiscovered = Set<WeaponPairKey>.from(discoveredFusions)
      ..addAll(outcome.allRunDiscoveredFusions);

    return copyWith(
      scrap: scrap + outcome.totalScrapAwarded,
      blueprints: blueprints + outcome.totalBlueprintsAwarded,
      highestStageUnlocked: nextHighest,
      clearedStages: nextCleared,
      discoveredFusions: nextDiscovered,
      totalRunsPlayed: totalRunsPlayed + 1,
      totalVictories: totalVictories + (outcome.isVictory ? 1 : 0),
    );
  }

  /// Returns a modified copy of this [PlayerProfile].
  PlayerProfile copyWith({
    int? scrap,
    int? blueprints,
    int? highestStageUnlocked,
    Set<int>? clearedStages,
    int? selectedStage,
    Map<PermanentUpgradeId, int>? upgradeLevels,
    Set<ChipId>? unlockedChips,
    List<ChipId>? equippedChips,
    Set<WeaponId>? unlockedWeapons,
    Set<WeaponPairKey>? discoveredFusions,
    HiveConfig? hiveConfig,
    bool? showFloatingCallouts,
    int? totalRunsPlayed,
    int? totalVictories,
  }) {
    final nextHighest = (highestStageUnlocked ?? this.highestStageUnlocked)
        .clamp(1, StageCatalog.totalStages);
    return PlayerProfile(
      schemaVersion: schemaVersion,
      scrap: math.max(0, scrap ?? this.scrap),
      blueprints: math.max(0, blueprints ?? this.blueprints),
      highestStageUnlocked: nextHighest,
      clearedStages: clearedStages ?? this.clearedStages,
      selectedStage: (selectedStage ?? this.selectedStage).clamp(
        1,
        nextHighest,
      ),
      upgradeLevels: upgradeLevels ?? this.upgradeLevels,
      unlockedChips: unlockedChips ?? this.unlockedChips,
      equippedChips: equippedChips ?? this.equippedChips,
      unlockedWeapons: unlockedWeapons ?? this.unlockedWeapons,
      discoveredFusions: discoveredFusions ?? this.discoveredFusions,
      hiveConfig: hiveConfig ?? this.hiveConfig,
      showFloatingCallouts: showFloatingCallouts ?? this.showFloatingCallouts,
      totalRunsPlayed: totalRunsPlayed ?? this.totalRunsPlayed,
      totalVictories: totalVictories ?? this.totalVictories,
    );
  }

  /// Serializes this [PlayerProfile] to a JSON-compatible map.
  Map<String, Object?> toJson() {
    final sortedCleared = clearedStages.toList()..sort();
    final sortedUnlockedChips = unlockedChips.map((c) => c.name).toList()
      ..sort();
    final sortedWeapons = unlockedWeapons.map((w) => w.name).toList()..sort();
    final sortedFusions = discoveredFusions.map((k) => k.id).toList()..sort();

    return <String, Object?>{
      'schemaVersion': schemaVersion,
      'scrap': scrap,
      'blueprints': blueprints,
      'highestStageUnlocked': highestStageUnlocked,
      'clearedStages': sortedCleared,
      'selectedStage': selectedStage,
      'upgradeLevels': <String, int>{
        for (final id in PermanentUpgradeId.values) id.name: upgradeLevel(id),
      },
      'unlockedChips': sortedUnlockedChips,
      'equippedChips': equippedChips.map((c) => c.name).toList(growable: false),
      'unlockedWeapons': sortedWeapons,
      'discoveredFusions': sortedFusions,
      'hiveConfig': hiveConfig.toJson(),
      'showFloatingCallouts': showFloatingCallouts,
      'totalRunsPlayed': totalRunsPlayed,
      'totalVictories': totalVictories,
    };
  }

  static T? _enumByName<T extends Enum>(List<T> values, String name) {
    for (final value in values) {
      if (value.name == name) {
        return value;
      }
    }
    return null;
  }
}
