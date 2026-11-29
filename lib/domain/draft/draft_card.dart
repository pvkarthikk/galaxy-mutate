import '../combat/element_type.dart';
import '../hive/mutations.dart';
import '../synergy/fusion_models.dart';
import '../weapons/weapon_id.dart';

/// Categories of level-up upgrade cards presented in the 3-card draft modal.
enum DraftCardKind { newTurret, weaponUpgrade, guardianAmmo, fusionCard }

/// Pure progression helper computing level-up XP thresholds.
abstract final class XpProgression {
  /// Returns XP needed to advance from [level] to `level + 1`.
  static int xpRequiredForLevel(int level) => 25 + (level - 1) * 20;
}

/// Immutable upgrade option shown in the level-up draft modal.
class DraftCard {
  /// Creates a [DraftCard].
  const DraftCard({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.element,
    this.weaponId,
    this.fusionPair,
    this.targetSlotIndex,
    this.nextLevel,
    this.isCounterSlot = false,
    this.counterReason,
    this.isGoldFusion = false,
  });

  /// Stable deduplication key within an offer.
  final String id;

  /// Mechanical effect category.
  final DraftCardKind kind;

  /// Primary card heading.
  final String title;

  /// Tactical description shown below [title].
  final String subtitle;

  /// Associated elemental accent.
  final ElementType element;

  /// Weapon affected by `newTurret` or `weaponUpgrade`, if any.
  final WeaponId? weaponId;

  /// Fusion pair unlocked by `fusionCard`, if any.
  final WeaponPairKey? fusionPair;

  /// Target dome socket (`0..3`) for turret equip/upgrade cards.
  final int? targetSlotIndex;

  /// Resulting weapon level (`1..5`) for turret cards.
  final int? nextLevel;

  /// Whether this card was guaranteed in Slot 1 to counter an active mutation.
  final bool isCounterSlot;

  /// Mutation counter explanation badge when [isCounterSlot] is `true`.
  final String? counterReason;

  /// Whether this card renders with the Gold Fusion frame.
  final bool isGoldFusion;

  /// Returns a copy marked as the guaranteed Counter Slot.
  DraftCard asCounterSlot(String reason) {
    return DraftCard(
      id: id,
      kind: kind,
      title: title,
      subtitle: subtitle,
      element: element,
      weaponId: weaponId,
      fusionPair: fusionPair,
      targetSlotIndex: targetSlotIndex,
      nextLevel: nextLevel,
      isCounterSlot: true,
      counterReason: reason,
      isGoldFusion: isGoldFusion,
    );
  }
}

/// Immutable snapshot of current combat loadout & mutations needed to roll
/// a 3-card level-up draft offer.
class DraftContext {
  /// Creates a [DraftContext].
  const DraftContext({
    required this.equippedSlots,
    required this.activeFusions,
    required this.guardianElement,
    required this.activeDamageMutations,
    required this.activeBehavioralMutation,
    required this.remainingRerolls,
    this.unlockedWeapons,
  });

  /// Currently mounted turrets keyed by dome slot (`0..3`).
  final Map<int, ({WeaponId weaponId, int level})> equippedSlots;

  /// Fusion pairs already unlocked in this run.
  final Set<WeaponPairKey> activeFusions;

  /// Current elemental affinity of the central Guardian weapon.
  final ElementType guardianElement;

  /// Active Axis-1 Damage Mutations.
  final List<DamageMutationId> activeDamageMutations;

  /// Active Axis-2 Behavioral Mutation, if any.
  final BehavioralMutationId? activeBehavioralMutation;

  /// Free rerolls available to the player.
  final int remainingRerolls;

  /// Unlocked weapons eligible for new turret drafts, or `null` for all 10.
  final Set<WeaponId>? unlockedWeapons;
}
