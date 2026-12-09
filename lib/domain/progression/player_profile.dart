import 'dart:math' as math;

import '../combat/wave_spec.dart';
import '../hive/hive_config.dart';
import '../synergy/fusion_models.dart';
import '../tutorial/tutorial_catalog.dart';
import '../weapons/weapon_id.dart';
import 'meta_upgrades.dart';
import 'offline_stats.dart';
import 'run_outcome.dart';
import 'save_schema_migrator.dart';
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
    this.swarmConfig = const SwarmWaveConfig.standard(),
    this.showFloatingCallouts = true,
    this.reducedVfx = false,
    this.soundEnabled = true,
    this.hapticsEnabled = true,
    this.totalRunsPlayed = 0,
    this.totalVictories = 0,
    Set<TutorialLessonId> completedTutorials = const <TutorialLessonId>{},
    this.tutorialDismissed = false,
    OfflineAnalyticsStats? analytics,
  }) : clearedStages = Set<int>.unmodifiable(clearedStages),
       upgradeLevels = Map<PermanentUpgradeId, int>.unmodifiable(upgradeLevels),
       unlockedChips = Set<ChipId>.unmodifiable(unlockedChips),
       equippedChips = List<ChipId>.unmodifiable(equippedChips),
       unlockedWeapons = Set<WeaponId>.unmodifiable(unlockedWeapons),
       discoveredFusions = Set<WeaponPairKey>.unmodifiable(discoveredFusions),
       completedTutorials = Set<TutorialLessonId>.unmodifiable(
         completedTutorials,
       ),
       analytics = analytics ?? OfflineAnalyticsStats.empty();

  /// Current JSON save schema version.
  static const int currentSchemaVersion = 3;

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
      swarmConfig: const SwarmWaveConfig.standard(),
      showFloatingCallouts: true,
      reducedVfx: false,
      soundEnabled: true,
      hapticsEnabled: true,
      totalRunsPlayed: 0,
      totalVictories: 0,
      completedTutorials: const <TutorialLessonId>{},
      tutorialDismissed: false,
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
      swarmConfig: source.swarmConfig,
      showFloatingCallouts: source.showFloatingCallouts,
      reducedVfx: source.reducedVfx,
      soundEnabled: source.soundEnabled,
      hapticsEnabled: source.hapticsEnabled,
      totalRunsPlayed: source.totalRunsPlayed,
      totalVictories: source.totalVictories,
      completedTutorials: Set<TutorialLessonId>.from(source.completedTutorials),
      tutorialDismissed: source.tutorialDismissed,
      analytics: source.analytics.deepCopy(),
    );
  }

  /// Deserializes a [PlayerProfile] safely, migrating older schemas and
  /// sanitizing invalid or missing fields without throwing type errors.
  factory PlayerProfile.fromJson(Map<String, Object?> json) {
    final migrated = SaveSchemaMigrator.migrate(json);

    final rawScrap = SaveSchemaMigrator.safeInt(migrated['scrap'], fallback: 0);
    final rawBlueprints = SaveSchemaMigrator.safeInt(
      migrated['blueprints'],
      fallback: 0,
    );
    final highestStage = SaveSchemaMigrator.safeInt(
      migrated['highestStageUnlocked'],
      fallback: 1,
    ).clamp(1, StageCatalog.totalStages);
    final selectedStage = SaveSchemaMigrator.safeInt(
      migrated['selectedStage'],
      fallback: 1,
    ).clamp(1, highestStage);

    final cleared = <int>{};
    final rawCleared = migrated['clearedStages'];
    if (rawCleared is List<Object?>) {
      for (final entry in rawCleared) {
        final stageNum = SaveSchemaMigrator.safeInt(entry, fallback: 0);
        if (stageNum >= 1 && stageNum <= StageCatalog.totalStages) {
          cleared.add(stageNum);
        }
      }
    }

    final upgrades = <PermanentUpgradeId, int>{
      for (final id in PermanentUpgradeId.values) id: 0,
    };
    final rawUpgrades = SaveSchemaMigrator.safeStringMap(
      migrated['upgradeLevels'],
    );
    if (rawUpgrades != null) {
      for (final id in PermanentUpgradeId.values) {
        final rawLv = SaveSchemaMigrator.safeInt(
          rawUpgrades[id.name],
          fallback: -1,
        );
        if (rawLv >= 0) {
          final spec = MetaProgressionCatalog.upgradeSpec(id);
          upgrades[id] = rawLv.clamp(0, spec.maxLevel);
        }
      }
    }

    final unlockedChips = <ChipId>{};
    final rawUnlockedChips = migrated['unlockedChips'];
    if (rawUnlockedChips is List<Object?>) {
      for (final item in rawUnlockedChips) {
        final name = SaveSchemaMigrator.safeString(item);
        if (name != null) {
          final match = _enumByName(ChipId.values, name);
          if (match != null) {
            unlockedChips.add(match);
          }
        }
      }
    }

    final equippedChips = <ChipId>[];
    final rawEquippedChips = migrated['equippedChips'];
    if (rawEquippedChips is List<Object?>) {
      for (final item in rawEquippedChips) {
        if (equippedChips.length >= MetaProgressionCatalog.maxEquippedChips) {
          break;
        }
        final name = SaveSchemaMigrator.safeString(item);
        if (name != null) {
          final match = _enumByName(ChipId.values, name);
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
    final rawUnlockedWeapons = migrated['unlockedWeapons'];
    if (rawUnlockedWeapons is List<Object?>) {
      for (final item in rawUnlockedWeapons) {
        final name = SaveSchemaMigrator.safeString(item);
        if (name != null) {
          final match = _enumByName(WeaponId.values, name);
          if (match != null) {
            unlockedWeapons.add(match);
          }
        }
      }
    }

    final discovered = <WeaponPairKey>{};
    final rawFusions = migrated['discoveredFusions'];
    if (rawFusions is List<Object?>) {
      for (final item in rawFusions) {
        final rawKey = SaveSchemaMigrator.safeString(item);
        if (rawKey != null) {
          final parsed = WeaponPairKey.tryParse(rawKey);
          if (parsed != null) {
            discovered.add(parsed);
          }
        }
      }
    }

    final rawHive = SaveSchemaMigrator.safeStringMap(migrated['hiveConfig']);
    final hiveConfig = rawHive != null
        ? HiveConfig.fromJson(rawHive)
        : const HiveConfig.standard();
    final swarmConfig = SwarmWaveConfig.fromJson(
      SaveSchemaMigrator.safeStringMap(migrated['swarmConfig']),
    );

    final completedTutorials = <TutorialLessonId>{};
    final rawTutorials = migrated['completedTutorials'];
    if (rawTutorials is List<Object?>) {
      for (final item in rawTutorials) {
        final name = SaveSchemaMigrator.safeString(item);
        if (name != null) {
          final match = _enumByName(TutorialLessonId.values, name);
          if (match != null) {
            completedTutorials.add(match);
          }
        }
      }
    }

    final totalRunsPlayed = math.max(
      0,
      SaveSchemaMigrator.safeInt(migrated['totalRunsPlayed'], fallback: 0),
    );
    final totalVictories = math.max(
      0,
      math.min(
        totalRunsPlayed,
        SaveSchemaMigrator.safeInt(migrated['totalVictories'], fallback: 0),
      ),
    );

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
      swarmConfig: swarmConfig,
      showFloatingCallouts: SaveSchemaMigrator.safeBool(
        migrated['showFloatingCallouts'],
        fallback: true,
      ),
      reducedVfx: SaveSchemaMigrator.safeBool(
        migrated['reducedVfx'],
        fallback: false,
      ),
      soundEnabled: SaveSchemaMigrator.safeBool(
        migrated['soundEnabled'],
        fallback: true,
      ),
      hapticsEnabled: SaveSchemaMigrator.safeBool(
        migrated['hapticsEnabled'],
        fallback: true,
      ),
      totalRunsPlayed: totalRunsPlayed,
      totalVictories: totalVictories,
      completedTutorials: completedTutorials,
      tutorialDismissed: SaveSchemaMigrator.safeBool(
        migrated['tutorialDismissed'],
        fallback: totalRunsPlayed > 0,
      ),
      analytics: OfflineAnalyticsStats.fromJson(
        SaveSchemaMigrator.safeStringMap(migrated['analytics']),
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

  /// Player's configured wave enemy density, cap & pacing settings.
  final SwarmWaveConfig swarmConfig;

  /// Whether floating combat damage/reaction callouts are shown in arena.
  final bool showFloatingCallouts;

  /// Whether reduced-motion / reduced-particle accessibility mode is active.
  final bool reducedVfx;

  /// Whether procedural combat and UI sound effects are enabled.
  final bool soundEnabled;

  /// Whether tactile haptic feedback is enabled for impacts and UI actions.
  final bool hapticsEnabled;

  /// Lifetime completed/ended runs.
  final int totalRunsPlayed;

  /// Lifetime Stage Boss victories.
  final int totalVictories;

  /// Completed Commander Academy interactive tutorial lessons.
  final Set<TutorialLessonId> completedTutorials;

  /// Whether the new-player Commander Academy prompt was dismissed or finished.
  final bool tutorialDismissed;

  /// Whether the Command Hub should highlight the Commander Academy card.
  bool get shouldHighlightTutorial =>
      !tutorialDismissed &&
      completedTutorials.length < TutorialLessonId.values.length;

  /// Offline-only cumulative stats, weapon usage, and recent run history.
  final OfflineAnalyticsStats analytics;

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
      swarmConfig: swarmConfig,
      showFloatingCallouts: showFloatingCallouts,
      reducedVfx: reducedVfx,
      soundEnabled: soundEnabled,
      hapticsEnabled: hapticsEnabled,
      totalRunsPlayed: totalRunsPlayed,
      totalVictories: totalVictories,
      completedTutorials: Set<TutorialLessonId>.from(completedTutorials),
      tutorialDismissed: tutorialDismissed,
      analytics: analytics.deepCopy(),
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
      analytics: analytics.recordRun(outcome),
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
    SwarmWaveConfig? swarmConfig,
    bool? showFloatingCallouts,
    bool? reducedVfx,
    bool? soundEnabled,
    bool? hapticsEnabled,
    int? totalRunsPlayed,
    int? totalVictories,
    Set<TutorialLessonId>? completedTutorials,
    bool? tutorialDismissed,
    OfflineAnalyticsStats? analytics,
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
      swarmConfig: swarmConfig ?? this.swarmConfig,
      showFloatingCallouts: showFloatingCallouts ?? this.showFloatingCallouts,
      reducedVfx: reducedVfx ?? this.reducedVfx,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      totalRunsPlayed: totalRunsPlayed ?? this.totalRunsPlayed,
      totalVictories: totalVictories ?? this.totalVictories,
      completedTutorials: completedTutorials ?? this.completedTutorials,
      tutorialDismissed: tutorialDismissed ?? this.tutorialDismissed,
      analytics: analytics ?? this.analytics,
    );
  }

  /// Serializes this [PlayerProfile] to a JSON-compatible map.
  Map<String, Object?> toJson() {
    final sortedCleared = clearedStages.toList()..sort();
    final sortedUnlockedChips = unlockedChips.map((c) => c.name).toList()
      ..sort();
    final sortedWeapons = unlockedWeapons.map((w) => w.name).toList()..sort();
    final sortedFusions = discoveredFusions.map((k) => k.id).toList()..sort();
    final sortedTutorials = completedTutorials.map((t) => t.name).toList()
      ..sort();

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
      'swarmConfig': swarmConfig.toJson(),
      'showFloatingCallouts': showFloatingCallouts,
      'reducedVfx': reducedVfx,
      'soundEnabled': soundEnabled,
      'hapticsEnabled': hapticsEnabled,
      'totalRunsPlayed': totalRunsPlayed,
      'totalVictories': totalVictories,
      'completedTutorials': sortedTutorials,
      'tutorialDismissed': tutorialDismissed,
      'analytics': analytics.toJson(),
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
