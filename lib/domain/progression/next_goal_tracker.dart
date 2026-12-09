import '../weapons/weapon_catalog.dart';
import '../weapons/weapon_id.dart';
import 'combo_codex.dart';
import 'meta_upgrades.dart';
import 'player_profile.dart';

/// Category of the player's closest short-term unlock or milestone goal.
enum NextGoalKind {
  weaponUnlock,
  chipUnlock,
  upgradeMilestone,
  upgradeLevel,
  codexMilestone,
}

/// Concrete "Almost There" short-term goal surfaced on Hub and Debrief screens.
class NextGoalSummary {
  /// Creates a [NextGoalSummary].
  const NextGoalSummary({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.currentValue,
    required this.targetValue,
    required this.unitLabel,
    this.upgradeId,
    this.chipId,
    this.weaponId,
  });

  /// Goal category.
  final NextGoalKind kind;

  /// Concise goal headline (e.g. `Guardian Core Lv.3 — Twin-Link Salvo`).
  final String title;

  /// Motivational "almost there" progress hint.
  final String subtitle;

  /// Current player progress toward [targetValue].
  final int currentValue;

  /// Required currency or discovery count.
  final int targetValue;

  /// Short currency/unit label (`'SCRAP'`, `'BP'`, `'COMBOS'`).
  final String unitLabel;

  /// Associated permanent upgrade, if applicable.
  final PermanentUpgradeId? upgradeId;

  /// Associated Chip, if applicable.
  final ChipId? chipId;

  /// Associated locked Weapon, if applicable.
  final WeaponId? weaponId;

  /// Normalized completion ratio in `[0.0, 1.0]`.
  double get progress =>
      targetValue <= 0 ? 1.0 : (currentValue / targetValue).clamp(0.0, 1.0);

  /// Whether the player can already claim or purchase this goal right now.
  bool get isReady => currentValue >= targetValue;

  /// Remaining delta needed to reach [targetValue].
  int get remaining =>
      currentValue >= targetValue ? 0 : targetValue - currentValue;
}

/// Computes the single highest-motivation short-term goal within reach for
/// [PlayerProfile] so players always see an "almost there" milestone.
abstract final class NextGoalTracker {
  /// Codex discovery milestone thresholds.
  static const List<int> codexMilestones = <int>[
    5,
    15,
    30,
    ComboCodexView.totalPairs,
  ];

  /// Returns the closest actionable or nearly-reachable goal for [profile],
  /// or `null` only if every single upgrade, chip, weapon, and codex pair is maxed.
  static NextGoalSummary? computeNextGoal(PlayerProfile profile) {
    final candidates = <NextGoalSummary>[];

    // 1. Blueprint Weapon unlock progress (2 BP).
    final lockedWeapon = _firstLockedWeapon(profile);
    if (lockedWeapon != null) {
      final def = WeaponCatalog.definitionFor(lockedWeapon);
      final cost = MetaProgressionCatalog.weaponUnlockBlueprintCost;
      final remaining = cost - profile.blueprints;
      candidates.add(
        NextGoalSummary(
          kind: NextGoalKind.weaponUnlock,
          title: 'Unlock ${def.displayName}',
          subtitle: remaining <= 0
              ? 'Ready to unlock in Armory!'
              : '$remaining BP away (${remaining == 1 ? '1 Mini-Boss' : '1 Stage Clear'})',
          currentValue: profile.blueprints,
          targetValue: cost,
          unitLabel: 'BP',
          weaponId: lockedWeapon,
        ),
      );
    }

    // 2. Permanent upgrade levels & mechanics-altering milestones.
    for (final spec in MetaProgressionCatalog.allUpgrades) {
      final cost = profile.nextUpgradeCost(spec.id);
      if (cost == null) {
        continue;
      }
      final nextLevel = profile.upgradeLevel(spec.id) + 1;
      final milestone = spec.milestoneAtLevel(nextLevel);
      final remaining = cost - profile.scrap;
      candidates.add(
        NextGoalSummary(
          kind: milestone != null
              ? NextGoalKind.upgradeMilestone
              : NextGoalKind.upgradeLevel,
          title: milestone != null
              ? '${spec.displayName} Lv.$nextLevel • ${milestone.name}'
              : '${spec.displayName} Lv.$nextLevel',
          subtitle: remaining <= 0
              ? (milestone != null
                    ? 'Ready! Unlocks ${milestone.effectSummary}'
                    : 'Ready to purchase!')
              : (milestone != null
                    ? '$remaining Scrap to unlock ${milestone.name}'
                    : '$remaining Scrap away'),
          currentValue: profile.scrap,
          targetValue: cost,
          unitLabel: 'SCRAP',
          upgradeId: spec.id,
        ),
      );
    }

    // 3. Tactical Chips not yet unlocked.
    for (final spec in MetaProgressionCatalog.allChips) {
      if (profile.unlockedChips.contains(spec.id)) {
        continue;
      }
      final remaining = spec.scrapCost - profile.scrap;
      candidates.add(
        NextGoalSummary(
          kind: NextGoalKind.chipUnlock,
          title: 'Chip: ${spec.displayName}',
          subtitle: remaining <= 0
              ? 'Ready to unlock & equip!'
              : '$remaining Scrap away • ${spec.shortTag}',
          currentValue: profile.scrap,
          targetValue: spec.scrapCost,
          unitLabel: 'SCRAP',
          chipId: spec.id,
        ),
      );
    }

    // 4. Combo Codex discovery milestone.
    final discoveredCount = profile.discoveredFusions.length;
    for (final target in codexMilestones) {
      if (discoveredCount < target) {
        final remaining = target - discoveredCount;
        candidates.add(
          NextGoalSummary(
            kind: NextGoalKind.codexMilestone,
            title: 'Combo Codex ($discoveredCount/$target)',
            subtitle:
                '$remaining fusion${remaining == 1 ? '' : 's'} to next mastery tier',
            currentValue: discoveredCount,
            targetValue: target,
            unitLabel: 'COMBOS',
          ),
        );
        break;
      }
    }

    if (candidates.isEmpty) {
      return null;
    }

    // Rank by readiness first (weapon > milestone > chip > level), then highest progress %.
    candidates.sort((a, b) {
      if (a.isReady != b.isReady) {
        return a.isReady ? -1 : 1;
      }
      if (a.isReady && b.isReady) {
        final prioA = _readyPriority(a.kind);
        final prioB = _readyPriority(b.kind);
        if (prioA != prioB) {
          return prioA.compareTo(prioB);
        }
        return a.targetValue.compareTo(b.targetValue);
      }
      final progCompare = b.progress.compareTo(a.progress);
      if (progCompare != 0) {
        return progCompare;
      }
      return _readyPriority(a.kind).compareTo(_readyPriority(b.kind));
    });

    return candidates.first;
  }

  /// Picks the single best affordable purchase for 1-tap Debrief reinvest.
  static NextGoalSummary? findBestAffordablePurchase(PlayerProfile profile) {
    final lockedWeapon = _firstLockedWeapon(profile);
    if (lockedWeapon != null && profile.canUnlockWeapon(lockedWeapon)) {
      final def = WeaponCatalog.definitionFor(lockedWeapon);
      return NextGoalSummary(
        kind: NextGoalKind.weaponUnlock,
        title: def.displayName,
        subtitle: 'Unlock ${def.element.displayName} turret',
        currentValue: profile.blueprints,
        targetValue: MetaProgressionCatalog.weaponUnlockBlueprintCost,
        unitLabel: 'BP',
        weaponId: lockedWeapon,
      );
    }

    // Prefer an affordable milestone upgrade if available.
    NextGoalSummary? cheapestUpgrade;
    for (final spec in MetaProgressionCatalog.allUpgrades) {
      final cost = profile.nextUpgradeCost(spec.id);
      if (cost == null || profile.scrap < cost) {
        continue;
      }
      final nextLevel = profile.upgradeLevel(spec.id) + 1;
      final milestone = spec.milestoneAtLevel(nextLevel);
      final candidate = NextGoalSummary(
        kind: milestone != null
            ? NextGoalKind.upgradeMilestone
            : NextGoalKind.upgradeLevel,
        title: milestone != null
            ? '${spec.displayName} (${milestone.name})'
            : spec.displayName,
        subtitle: milestone?.effectSummary ?? spec.description,
        currentValue: profile.scrap,
        targetValue: cost,
        unitLabel: 'SCRAP',
        upgradeId: spec.id,
      );
      if (milestone != null) {
        return candidate;
      }
      if (cheapestUpgrade == null || cost < cheapestUpgrade.targetValue) {
        cheapestUpgrade = candidate;
      }
    }

    // Next, check affordable Chip if the player still has an empty Chip slot.
    if (profile.equippedChips.length <
        MetaProgressionCatalog.maxEquippedChips) {
      for (final spec in MetaProgressionCatalog.allChips) {
        if (profile.canAffordChip(spec.id)) {
          return NextGoalSummary(
            kind: NextGoalKind.chipUnlock,
            title: '${spec.displayName} Chip',
            subtitle: spec.description,
            currentValue: profile.scrap,
            targetValue: spec.scrapCost,
            unitLabel: 'SCRAP',
            chipId: spec.id,
          );
        }
      }
    }

    return cheapestUpgrade;
  }

  static WeaponId? _firstLockedWeapon(PlayerProfile profile) {
    for (final def in WeaponCatalog.all) {
      if (!profile.unlockedWeapons.contains(def.id)) {
        return def.id;
      }
    }
    return null;
  }

  static int _readyPriority(NextGoalKind kind) {
    return switch (kind) {
      NextGoalKind.weaponUnlock => 0,
      NextGoalKind.upgradeMilestone => 1,
      NextGoalKind.chipUnlock => 2,
      NextGoalKind.upgradeLevel => 3,
      NextGoalKind.codexMilestone => 4,
    };
  }
}
