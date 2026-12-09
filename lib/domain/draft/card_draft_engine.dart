import 'dart:math' as math;

import '../combat/element_type.dart';
import '../hive/mutations.dart';
import '../synergy/fusion_matrix.dart';
import '../synergy/fusion_models.dart';
import '../weapons/weapon_catalog.dart';
import '../weapons/weapon_id.dart';
import 'draft_card.dart';

/// Generates 3-card level-up offers with anti-RNG Counter Slot guarantees
/// and Gold Fusion Card unlocking when two equipped turrets hit Lv.2+.
class CardDraftEngine {
  /// Creates a [CardDraftEngine] with optional deterministic [random].
  CardDraftEngine({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;

  /// Returns all unfused distinct weapon pairs equipped at Lv.2+ in [context].
  List<WeaponPairKey> eligibleUnfusedPairs(DraftContext context) {
    final slots = context.equippedSlots.entries.toList(growable: false);
    final eligible = <WeaponPairKey>[];
    final seen = <WeaponPairKey>{};
    for (var i = 0; i < slots.length; i++) {
      for (var j = i + 1; j < slots.length; j++) {
        final a = slots[i].value;
        final b = slots[j].value;
        if (!FusionCatalog.isEligiblePair(
          a: a.weaponId,
          levelA: a.level,
          b: b.weaponId,
          levelB: b.level,
        )) {
          continue;
        }
        final key = WeaponPairKey(a.weaponId, b.weaponId);
        if (!context.activeFusions.contains(key) && seen.add(key)) {
          eligible.add(key);
        }
      }
    }
    return eligible;
  }

  /// Generates 3 distinct [DraftCard]s tailored to [context].
  ///
  /// When at least one Damage or Behavioral mutation is active, Slot 1 (`[0]`)
  /// strictly picks a card countering an active mutation's weakness.
  /// When [preferUpgradeOrFusion] is `true` (Tactical Reroll Cache Lv.2),
  /// guarantees a Gold Fusion or Turret Upgrade card if eligible.
  List<DraftCard> generateOffer(
    DraftContext context, {
    bool preferUpgradeOrFusion = false,
  }) {
    final allCandidates = _buildAllCandidates(context);
    final chosen = <DraftCard>[];
    final usedIds = <String>{};

    final counterCard = _pickCounterSlotCard(context, allCandidates);
    if (counterCard != null) {
      chosen.add(counterCard);
      usedIds.add(counterCard.id);
    }

    // Prioritize offering at least one Gold Fusion Card if unlocked.
    final fusionCandidates = allCandidates
        .where((c) => c.isGoldFusion && !usedIds.contains(c.id))
        .toList(growable: false);
    if (fusionCandidates.isNotEmpty && chosen.length < 3) {
      final pick = fusionCandidates[_random.nextInt(fusionCandidates.length)];
      chosen.add(pick);
      usedIds.add(pick.id);
    }

    if (preferUpgradeOrFusion &&
        chosen.length < 3 &&
        !chosen.any(
          (c) =>
              c.kind == DraftCardKind.fusionCard ||
              c.kind == DraftCardKind.weaponUpgrade,
        )) {
      final upgrades = allCandidates
          .where(
            (c) =>
                c.kind == DraftCardKind.weaponUpgrade &&
                !usedIds.contains(c.id),
          )
          .toList(growable: false);
      if (upgrades.isNotEmpty) {
        final pick = upgrades[_random.nextInt(upgrades.length)];
        chosen.add(pick);
        usedIds.add(pick.id);
      }
    }

    final remainingPool = allCandidates
        .where((c) => !usedIds.contains(c.id))
        .toList();
    remainingPool.shuffle(_random);

    for (final candidate in remainingPool) {
      if (chosen.length >= 3) {
        break;
      }
      chosen.add(candidate);
      usedIds.add(candidate.id);
    }

    // Defensive fallback if fewer than 3 distinct candidates existed.
    for (final element in ElementType.values) {
      if (chosen.length >= 3) {
        break;
      }
      final fallback = _guardianAmmoCard(element);
      if (usedIds.add(fallback.id)) {
        chosen.add(fallback);
      }
    }

    return List<DraftCard>.unmodifiable(chosen.take(3));
  }

  DraftCard? _pickCounterSlotCard(
    DraftContext context,
    List<DraftCard> candidates,
  ) {
    final targets =
        <
          ({ElementType element, Set<WeaponId> preferredWeapons, String reason})
        >[];

    for (final mutationId in context.activeDamageMutations) {
      final spec = MutationCatalog.damageSpec(mutationId);
      targets.add((
        element: spec.weaknessElement,
        preferredWeapons: WeaponCatalog.byElement(spec.weaknessElement)
            .map((w) => w.id)
            .toSet(),
        reason: 'Weakness: ${spec.displayName}',
      ));
    }

    if (context.activeBehavioralMutation != null) {
      final spec = MutationCatalog.behavioralSpec(
        context.activeBehavioralMutation!,
      );
      targets.add((
        element: spec.counterElement,
        preferredWeapons: spec.counterWeapons.toSet(),
        reason: 'Counters ${spec.displayName}',
      ));
    }

    if (targets.isEmpty) {
      return null;
    }

    for (final target in targets) {
      // 1. Gold Fusion involving a preferred counter weapon or counter element.
      for (final card in candidates) {
        if (card.kind != DraftCardKind.fusionCard || card.fusionPair == null) {
          continue;
        }
        final pair = card.fusionPair!;
        final defA = WeaponCatalog.definitionFor(pair.first);
        final defB = WeaponCatalog.definitionFor(pair.second);
        final matches =
            target.preferredWeapons.contains(pair.first) ||
            target.preferredWeapons.contains(pair.second) ||
            defA.element == target.element ||
            defB.element == target.element;
        if (matches) {
          return card.asCounterSlot(target.reason);
        }
      }

      // 2. Existing turret upgrade matching preferred counter weapon/element.
      for (final card in candidates) {
        if (card.kind == DraftCardKind.weaponUpgrade &&
            card.weaponId != null &&
            (target.preferredWeapons.contains(card.weaponId) ||
                card.element == target.element)) {
          return card.asCounterSlot(target.reason);
        }
      }

      // 3. New turret in an empty dome slot matching counter weapon/element.
      for (final card in candidates) {
        if (card.kind == DraftCardKind.newTurret &&
            card.weaponId != null &&
            (target.preferredWeapons.contains(card.weaponId) ||
                card.element == target.element)) {
          return card.asCounterSlot(target.reason);
        }
      }

      // 4. Universal fallback: Guardian Elemental Ammo matching counter element.
      return _guardianAmmoCard(target.element).asCounterSlot(target.reason);
    }

    return null;
  }

  List<DraftCard> _buildAllCandidates(DraftContext context) {
    final candidates = <DraftCard>[];

    // Gold Fusion Cards when >= 2 equipped distinct weapons are Lv.2+.
    for (final pairKey in eligibleUnfusedPairs(context)) {
      final spec = FusionCatalog.pairFor(pairKey.first, pairKey.second);
      final defA = WeaponCatalog.definitionFor(pairKey.first);
      candidates.add(
        DraftCard(
          id: 'fusion_${pairKey.id}',
          kind: DraftCardKind.fusionCard,
          title: spec.pairName,
          subtitle: spec.summary,
          element: defA.element,
          fusionPair: pairKey,
          isGoldFusion: true,
        ),
      );
    }

    // Weapon Upgrades for equipped turrets below Lv.5.
    for (final entry in context.equippedSlots.entries) {
      if (entry.value.level >= 5) {
        continue;
      }
      final def = WeaponCatalog.definitionFor(entry.value.weaponId);
      final currentStats = def.statsForLevel(entry.value.level);
      final nextLevel = entry.value.level + 1;
      final nextStats = def.statsForLevel(nextLevel);
      final deltaNotes = <String>[];
      if (nextStats.projectileCount > currentStats.projectileCount) {
        final diff = nextStats.projectileCount - currentStats.projectileCount;
        deltaNotes.add('+$diff shot${diff == 1 ? '' : 's'}');
      }
      if (nextLevel == 2) {
        deltaNotes.add('Unlocks Fusions');
      }
      final extra = deltaNotes.isEmpty ? '' : ' • ${deltaNotes.join(' • ')}';
      candidates.add(
        DraftCard(
          id: 'upgrade_${entry.key}_${def.id.name}_lv$nextLevel',
          kind: DraftCardKind.weaponUpgrade,
          title: '${def.displayName} Lv.$nextLevel',
          subtitle:
              'Upgrade T${entry.key + 1} ${def.displayName} (${def.element.displayName})$extra.',
          element: def.element,
          weaponId: def.id,
          targetSlotIndex: entry.key,
          nextLevel: nextLevel,
        ),
      );
    }

    // New Turret cards when fewer than 4 dome slots are filled.
    final emptySlot = _firstEmptySlot(context.equippedSlots);
    if (emptySlot != null) {
      for (final def in WeaponCatalog.all) {
        if (context.unlockedWeapons != null &&
            !context.unlockedWeapons!.contains(def.id)) {
          continue;
        }
        candidates.add(
          DraftCard(
            id: 'new_${emptySlot}_${def.id.name}',
            kind: DraftCardKind.newTurret,
            title: 'Deploy ${def.displayName}',
            subtitle:
                'Mount ${def.element.displayName} turret in T${emptySlot + 1}. ${def.description}',
            element: def.element,
            weaponId: def.id,
            targetSlotIndex: emptySlot,
            nextLevel: 1,
          ),
        );
      }
    }

    // Guardian Elemental Ammo boosts with signature mechanics.
    for (final element in ElementType.values) {
      candidates.add(_guardianAmmoCard(element));
    }

    return candidates;
  }

  int? _firstEmptySlot(Map<int, ({WeaponId weaponId, int level})> equipped) {
    // Prefer inner mounts T2 (1), T3 (2) before flank mounts T1 (0), T4 (3).
    for (final slot in const <int>[1, 2, 0, 3]) {
      if (!equipped.containsKey(slot)) {
        return slot;
      }
    }
    return null;
  }

  DraftCard _guardianAmmoCard(ElementType element) {
    final perk = switch (element) {
      ElementType.kinetic => 'Knockback slug (+15% dmg)',
      ElementType.thermal => 'Incendiary splash blast (+15% dmg)',
      ElementType.electric => 'Chains arc spark to nearby foe (+15% dmg)',
      ElementType.energy => 'Pierces through 1 extra enemy (+15% dmg)',
      ElementType.swarmControl => 'Spawns homing micro-wasp on kill (+15% dmg)',
    };
    return DraftCard(
      id: 'guardian_ammo_${element.name}',
      kind: DraftCardKind.guardianAmmo,
      title: '${element.displayName} Guardian Ammo',
      subtitle: 'Infuse Guardian with ${element.displayName}: $perk.',
      element: element,
    );
  }
}
