import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/arena_constants.dart';
import 'package:galaxy_mutate/domain/combat/damage_resolver.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/domain/combat/stage_director.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/combat/target_priority.dart';
import 'package:galaxy_mutate/domain/combat/target_selector.dart';
import 'package:galaxy_mutate/domain/combat/wave_spec.dart';
import 'package:galaxy_mutate/domain/draft/card_draft_engine.dart';
import 'package:galaxy_mutate/domain/draft/draft_card.dart';
import 'package:galaxy_mutate/domain/hive/hive_config.dart';
import 'package:galaxy_mutate/domain/hive/hive_evolution_engine.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/hive/telemetry_tracker.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/progression/run_outcome.dart';
import 'package:galaxy_mutate/domain/progression/stage_catalog.dart';
import 'package:galaxy_mutate/domain/synergy/element_reaction.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_matrix.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_catalog.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

class _SimEnemy {
  _SimEnemy({
    required this.id,
    required this.stats,
    required this.maxHp,
    required this.damageMultiplier,
    required this.x,
    required this.y,
    required this.spawnedAtSeconds,
    required this.behavioralMutation,
  }) : hp = maxHp,
       isTargetable =
           behavioralMutation != BehavioralMutationId.cloakedStalkers;

  final String id;
  final EnemyArchetypeStats stats;
  final double maxHp;
  final double damageMultiplier;
  final double x;
  double y;
  final double spawnedAtSeconds;
  double hp;
  final BehavioralMutationId? behavioralMutation;
  bool isTargetable;
  bool hasBlinked = false;
  double behaviorTimer = 0.0;
  double nextEmpAt = 0.8;
  double nextAcidAt = 0.5;
  final EnemyStatusContainer statuses = EnemyStatusContainer();

  bool get isDead => hp <= 0.0;
}

class _SimTurret {
  _SimTurret({required this.slot, required this.weaponId, required this.level});

  final int slot;
  WeaponId weaponId;
  int level;
  double cooldown = 0.0;
  double jamTimer = 0.0;
}

class _SimResult {
  const _SimResult({
    required this.outcome,
    required this.peakActiveEnemies,
    required this.elapsedSeconds,
    required this.nonFiniteEvents,
    required this.hitCount,
    required this.damageByWeapon,
    required this.totalDamage,
    required this.dps,
    required this.averageEnemySurvivalSeconds,
    required this.reactionTriggerCount,
    required this.fusionActivationCount,
    required this.mutationMetrics,
  });

  final RunOutcomeSummary outcome;
  final int peakActiveEnemies;
  final double elapsedSeconds;
  final int nonFiniteEvents;
  final int hitCount;
  final Map<WeaponId, double> damageByWeapon;
  final double totalDamage;
  final double dps;
  final double averageEnemySurvivalSeconds;
  final int reactionTriggerCount;
  final int fusionActivationCount;
  final MutationEffectivenessMetrics mutationMetrics;
}

enum _DraftStrategy { optimalCounter, stubbornSingleElement }

_SimResult _simulateStage({
  required int stageNumber,
  required PlayerProfile profile,
  required _DraftStrategy strategy,
  int seed = 42,
  HiveConfig hiveConfig = const HiveConfig.standard(),
  Map<int, ({WeaponId weaponId, int level})>? startingLoadout,
}) {
  final modifiers = RunModifiers.fromProfile(profile);
  final stageDef = StageCatalog.stageFor(stageNumber);
  final waves = StageWaveCatalog.buildStageWaves(stageNumber: stageNumber);
  final director = StageDirector(waves: waves, seed: seed);
  final hiveEngine = HiveEvolutionEngine(config: hiveConfig);
  final telemetry = TelemetryTracker();
  final reactionEngine = ElementReactionEngine();
  final discoveryTracker = ComboDiscoveryTracker(
    initialDiscovered: profile.discoveredFusions,
  );
  final payloadDispatcher = PayloadDispatcher(
    discoveryTracker: discoveryTracker,
  );
  final resolver = DamageResolver(
    random: math.Random(seed),
    reactionEngine: reactionEngine,
    hiveEngine: hiveEngine,
    reactionDamageMultiplier: modifiers.reactionDamageMultiplier,
    counterWeaknessBonusMultiplier: modifiers.counterWeaknessBonusMultiplier,
  );
  final draftEngine = CardDraftEngine(random: math.Random(seed + 17));

  var runState = RunState.initial(
    stageNumber: stageNumber,
    domeMaxHp: modifiers.domeMaxHp,
    domeMaxShield: modifiers.domeMaxShield,
    shieldRegenPerSecond: modifiers.shieldRegenPerSecond,
    startingRerolls: modifiers.startingRerolls,
    baseGuardianDamageMultiplier: modifiers.baseGuardianDamageMultiplier,
  );

  final turrets = <int, _SimTurret>{};
  if (startingLoadout != null) {
    for (final entry in startingLoadout.entries) {
      turrets[entry.key] = _SimTurret(
        slot: entry.key,
        weaponId: entry.value.weaponId,
        level: entry.value.level,
      );
    }
    final list = turrets.values.toList(growable: false);
    for (var i = 0; i < list.length; i++) {
      for (var j = i + 1; j < list.length; j++) {
        if (FusionCatalog.isEligiblePair(
          a: list[i].weaponId,
          levelA: list[i].level,
          b: list[j].weaponId,
          levelB: list[j].level,
        )) {
          payloadDispatcher.activateFusion(list[i].weaponId, list[j].weaponId);
        }
      }
    }
  } else if (modifiers.hasTurretStartChip) {
    turrets[1] = _SimTurret(
      slot: 1,
      weaponId: modifiers.starterTurretWeapon,
      level: 1,
    );
  }

  final enemies = <_SimEnemy>[];
  final damageByWeapon = <WeaponId, double>{};
  var enemySeq = 0;
  var guardianCooldown = 0.0;
  var elapsed = 0.0;
  var peakEnemies = 0;
  var nonFiniteCount = 0;
  var hitCount = 0;
  var totalDamage = 0.0;
  var totalEnemySurvivalSeconds = 0.0;
  var killedEnemies = 0;
  const dt = 0.10;
  const maxSeconds = 360.0;

  void applyEnemyDamage(
    _SimEnemy target,
    DamageRequest req, {
    required bool triggerPayloads,
    double knockback = 0.0,
  }) {
    if (target.isDead) {
      return;
    }
    final hit = resolver.resolve(
      request: req,
      targetCurrentHp: target.hp,
      targetStatuses: target.statuses,
      elapsedTimeSeconds: elapsed,
    );
    hitCount++;
    if (!hit.finalDamage.isFinite || hit.finalDamage < 0) {
      nonFiniteCount++;
      return;
    }
    if (hit.finalDamage > 0) {
      telemetry.recordDamage(hit.element, hit.finalDamage);
      totalDamage += hit.finalDamage;
      if (hit.sourceWeaponId != null) {
        damageByWeapon[hit.sourceWeaponId!] =
            (damageByWeapon[hit.sourceWeaponId!] ?? 0.0) + hit.finalDamage;
      }
      target.hp -= hit.finalDamage;
    }

    if (hit.sourceWeaponId == WeaponId.gravityVortex ||
        hit.sourceWeaponId == WeaponId.flamewheel ||
        hit.sourceWeaponId == WeaponId.prismLaser) {
      target.isTargetable = true;
    }

    var totalKnockback = knockback;
    for (final reaction in hit.triggeredReactions) {
      totalKnockback += reaction.spec.knockback;
    }
    if (totalKnockback > 0 && !target.isDead) {
      target.y = math.max(
        ArenaConstants.spawnY,
        target.y - totalKnockback * hiveEngine.knockbackMultiplier,
      );
    }

    for (final reaction in hit.triggeredReactions) {
      for (final other in enemies) {
        if (other.id == target.id || other.isDead) {
          continue;
        }
        if ((other.y - target.y).abs() <= reaction.spec.aoeRadius) {
          applyEnemyDamage(
            other,
            DamageRequest(
              targetEnemyId: other.id,
              baseDamage: reaction.bonusDamage * 0.70,
              element: reaction.spec.elementB,
              applyElementStatus: false,
              isReactionDamage: true,
              recursionDepth: hit.recursionDepth,
              targetX: other.x,
              targetY: other.y,
            ),
            triggerPayloads: false,
          );
          break;
        }
      }
    }

    if (triggerPayloads) {
      final commands = payloadDispatcher.onHitEvent(
        hit,
        elapsedTimeSeconds: elapsed,
      );
      for (final cmd in commands) {
        if (!target.isDead) {
          applyEnemyDamage(
            target,
            DamageRequest(
              targetEnemyId: target.id,
              baseDamage: cmd.damage,
              element: cmd.element,
              sourceWeaponId: cmd.payloadWeapon,
              recursionDepth: cmd.recursionDepth,
              targetX: target.x,
              targetY: target.y,
            ),
            triggerPayloads: false,
          );
        }
      }
    }
  }

  void resolveDraft() {
    while (runState.canLevelUp) {
      runState = runState.consumeLevelUp();
      final ctx = DraftContext(
        equippedSlots: <int, ({WeaponId weaponId, int level})>{
          for (final t in turrets.values)
            t.slot: (weaponId: t.weaponId, level: t.level),
        },
        activeFusions: payloadDispatcher.activeFusions,
        guardianElement: runState.guardianElement,
        activeDamageMutations: hiveEngine.activeDamageMutations,
        activeBehavioralMutation: hiveEngine.activeBehavioralMutation,
        remainingRerolls: runState.rerollsRemaining,
        unlockedWeapons: modifiers.unlockedWeapons,
      );
      final offer = draftEngine.generateOffer(ctx);
      final picked = _chooseCard(
        offer: offer,
        turrets: turrets,
        strategy: strategy,
      );
      switch (picked.kind) {
        case DraftCardKind.newTurret:
          if (picked.targetSlotIndex != null && picked.weaponId != null) {
            turrets[picked.targetSlotIndex!] = _SimTurret(
              slot: picked.targetSlotIndex!,
              weaponId: picked.weaponId!,
              level: picked.nextLevel ?? 1,
            );
            telemetry.recordCardPick(picked.weaponId!);
          }
        case DraftCardKind.weaponUpgrade:
          if (picked.targetSlotIndex != null && picked.weaponId != null) {
            final t = turrets[picked.targetSlotIndex!];
            if (t != null) {
              t.level = math.min(5, t.level + 1);
              telemetry.recordCardPick(picked.weaponId!);
            }
          }
        case DraftCardKind.guardianAmmo:
          runState = runState.applyGuardianAmmo(picked.element);
        case DraftCardKind.fusionCard:
          if (picked.fusionPair != null) {
            payloadDispatcher.activateFusion(
              picked.fusionPair!.first,
              picked.fusionPair!.second,
            );
          }
      }
    }
  }

  while (runState.status == RunStatus.active && elapsed < maxSeconds) {
    elapsed += dt;
    runState = runState
        .tickShieldRegen(dt)
        .tickUltimates(dt * modifiers.ultimateChargeRateMultiplier);

    final prevWave = runState.currentWave;
    final spawns = director.update(dt, activeEnemyCount: enemies.length);
    for (final ins in spawns) {
      final arch = EnemyArchetypeCatalog.statsFor(ins.archetype);
      enemies.add(
        _SimEnemy(
          id: 'sim_${++enemySeq}',
          stats: arch,
          maxHp: arch.baseHp * ins.hpMultiplier,
          damageMultiplier: ins.damageMultiplier,
          x:
              ArenaConstants.spawnMinX +
              ins.normalizedX *
                  (ArenaConstants.spawnMaxX - ArenaConstants.spawnMinX),
          y: ArenaConstants.spawnY,
          spawnedAtSeconds: elapsed,
          behavioralMutation: hiveEngine.activeBehavioralMutation,
        ),
      );
    }
    peakEnemies = math.max(peakEnemies, enemies.length);

    runState = runState.advanceWave(director.currentWaveNumber);
    if (runState.currentWave > prevWave) {
      hiveEngine.onWaveStarted(runState.currentWave, telemetry);
    }

    if (strategy == _DraftStrategy.optimalCounter && enemies.isNotEmpty) {
      if (runState.overdriveUlt.isReady && enemies.length >= 3) {
        runState = runState.triggerOverdriveUlt();
      }
      if (runState.orbitalUlt.isReady &&
          (runState.domeShield < runState.domeMaxShield * 0.7 ||
              enemies.any((e) => !e.isTargetable || e.y > 420.0))) {
        runState = runState.triggerOrbitalUlt();
        for (final e in enemies) {
          e.isTargetable = true;
          e.y = math.max(ArenaConstants.spawnY, e.y - 20.0);
          applyEnemyDamage(
            e,
            DamageRequest(
              targetEnemyId: e.id,
              baseDamage: 36.0,
              element: ElementType.electric,
              appliedStatusTag: StatusTag.shocked,
              statusDurationSeconds: 3.0,
              targetX: e.x,
              targetY: e.y,
            ),
            triggerPayloads: false,
          );
        }
      }
    }

    final fireRateMult = runState.overdriveUlt.isActive ? 2.0 : 1.0;
    TargetCandidate? pickTarget() {
      final candidates = enemies
          .where((e) => !e.isDead && e.isTargetable)
          .map(
            (e) => TargetCandidate(
              id: e.id,
              x: e.x,
              y: e.y,
              hp: e.hp,
              maxHp: e.maxHp,
              archetype: e.stats.archetype,
              isMutated: hiveEngine.activeDamageMutations.isNotEmpty,
              isTargetable: e.isTargetable,
            ),
          )
          .toList(growable: false);
      return TargetSelector.selectTarget(
        candidates: candidates,
        priority: TargetPriority.nearest,
      );
    }

    // Guardian weapon fire
    guardianCooldown -= dt * fireRateMult;
    if (guardianCooldown <= 0 && enemies.isNotEmpty) {
      final targetCand = pickTarget();
      if (targetCand != null) {
        final target = enemies.firstWhere((e) => e.id == targetCand.id);
        guardianCooldown = 0.42;
        applyEnemyDamage(
          target,
          DamageRequest(
            targetEnemyId: target.id,
            baseDamage: 14.0 * runState.guardianDamageMultiplier,
            element: runState.guardianElement,
            targetX: target.x,
            targetY: target.y,
          ),
          triggerPayloads: false,
        );
      }
    }

    // Mounted modular turrets
    for (final turret in turrets.values) {
      if (turret.jamTimer > 0) {
        turret.jamTimer = math.max(0.0, turret.jamTimer - dt);
        continue;
      }
      turret.cooldown -= dt * fireRateMult;
      if (turret.cooldown > 0 || enemies.isEmpty) {
        continue;
      }
      final def = WeaponCatalog.definitionFor(turret.weaponId);
      final stats = def.statsForLevel(turret.level);
      final targetCand = pickTarget();
      if (targetCand == null) {
        continue;
      }
      turret.cooldown = stats.fireIntervalSeconds;
      final multiHitCap = math.min(
        enemies.length,
        math.max(1, stats.projectileCount),
      );
      var hitsApplied = 0;
      for (final enemy in enemies) {
        if (enemy.isDead || !enemy.isTargetable) {
          continue;
        }
        applyEnemyDamage(
          enemy,
          DamageRequest(
            targetEnemyId: enemy.id,
            baseDamage: stats.damage,
            element: def.element,
            sourceWeaponId: def.id,
            critChance: stats.critChance,
            critMultiplier: stats.critMultiplier,
            appliedStatusTag: def.statusTag,
            statusDurationSeconds: stats.statusDurationSeconds,
            statusPotency: stats.statusPotency,
            targetX: enemy.x,
            targetY: enemy.y,
          ),
          triggerPayloads: hitsApplied == 0,
          knockback: def.deliveryKind == WeaponDeliveryKind.coneProjectiles
              ? stats.specialPower * 0.4
              : 0.0,
        );
        hitsApplied++;
        if (hitsApplied >= multiHitCap) {
          break;
        }
      }
    }

    // Update enemy DoT, behavioral mutations, movement, and dome breaches
    for (var i = enemies.length - 1; i >= 0; i--) {
      final e = enemies[i];
      if (!e.hp.isFinite || !e.y.isFinite) {
        nonFiniteCount++;
        enemies.removeAt(i);
        continue;
      }
      if (!e.isDead) {
        final burnDmg = e.statuses.tick(dt);
        if (burnDmg > 0) {
          e.hp -= burnDmg;
        }
      }
      if (e.isDead) {
        killedEnemies++;
        totalEnemySurvivalSeconds += math.max(
          0.0,
          elapsed - e.spawnedAtSeconds,
        );
        telemetry.recordKill(
          y: e.y,
          wasFocused: false,
          hadControlTag:
              e.statuses.hasTag(StatusTag.pulled) ||
              e.statuses.hasTag(StatusTag.burning) ||
              e.statuses.hasTag(StatusTag.marked),
        );
        final isMiniBoss = e.stats.archetype == EnemyArchetype.miniBoss;
        final isStageBoss = e.stats.archetype == EnemyArchetype.stageBoss;
        final scaledScrap =
            (e.stats.scrapReward *
                    stageDef.scrapMultiplier *
                    modifiers.scrapEarnedMultiplier)
                .round();
        runState = runState.recordEnemyKill(
          enemyId: e.id,
          xp: e.stats.xpReward,
          scrap: scaledScrap,
          blueprints: isStageBoss ? 2 : (isMiniBoss ? 1 : 0),
          isMiniBoss: isMiniBoss,
          isStageBoss: isStageBoss,
          healOnBossKill: modifiers.hasBossKillHealChip,
        );
        reactionEngine.clearEnemy(e.id);
        enemies.removeAt(i);
        resolveDraft();
        continue;
      }

      var halted = false;
      switch (e.behavioralMutation) {
        case BehavioralMutationId.voidBlinkers:
          if (!e.hasBlinked && e.y >= 16.0) {
            e.behaviorTimer += dt;
            if (e.behaviorTimer >= 0.65) {
              e.hasBlinked = true;
              e.behaviorTimer = 0.0;
              e.y = math.max(e.y, 332.0);
            }
          }
        case BehavioralMutationId.empDisruptors:
          if (e.y >= 110.0) {
            e.behaviorTimer += dt;
            if (e.behaviorTimer >= e.nextEmpAt && turrets.isNotEmpty) {
              e.behaviorTimer = 0.0;
              e.nextEmpAt = 5.0;
              final topTurret = turrets.values.reduce(
                (a, b) => a.level >= b.level ? a : b,
              );
              topTurret.jamTimer = 4.0;
            }
          }
        case BehavioralMutationId.cloakedStalkers:
          if (!e.isTargetable && e.y >= ArenaConstants.dangerLineY) {
            e.isTargetable = true;
          }
        case BehavioralMutationId.acidSpitters:
          if (e.y >= 505.0) {
            halted = true;
            e.y = 505.0;
            e.behaviorTimer += dt;
            if (e.behaviorTimer >= e.nextAcidAt) {
              e.behaviorTimer = 0.0;
              e.nextAcidAt = 2.6;
              runState = runState
                  .applyDomeDamage(4.0 * e.damageMultiplier)
                  .suppressShieldRegen(4.0);
            }
          }
        case null:
          break;
      }

      if (!halted) {
        e.y +=
            e.stats.moveSpeed *
            e.statuses.movementSpeedMultiplier *
            hiveEngine.enemySpeedMultiplier *
            dt;
      }

      if (ArenaConstants.hasReachedDome(e.x, e.y, e.stats.radius)) {
        final domeDmg = e.stats.domeDamage * e.damageMultiplier;
        telemetry.recordDomeDamage(domeDmg);
        runState = runState.applyDomeDamage(domeDmg);
        reactionEngine.clearEnemy(e.id);
        enemies.removeAt(i);
      }
    }

    if (runState.status == RunStatus.active &&
        director.isStageCompleted &&
        enemies.isEmpty) {
      runState = runState.markVictory();
    }
  }

  final summary = ProgressionEconomy.buildRunOutcome(
    stageNumber: stageNumber,
    isVictory: runState.status == RunStatus.victory,
    waveReached: runState.currentWave,
    enemiesDefeated: runState.enemiesDefeated,
    runScrapEarned: runState.scrapEarned,
    runBlueprintsEarned: runState.blueprintsEarned,
    runDiscoveredFusions: discoveryTracker.discoveredPairs,
    previouslyDiscoveredFusions: profile.discoveredFusions,
    telemetrySnapshot: telemetry.snapshot(),
    triggeredDamageMutations: hiveEngine.activeDamageMutations,
    triggeredBehavioralMutation: hiveEngine.activeBehavioralMutation,
  );

  return _SimResult(
    outcome: summary,
    peakActiveEnemies: peakEnemies,
    elapsedSeconds: elapsed,
    nonFiniteEvents: nonFiniteCount,
    hitCount: hitCount,
    damageByWeapon: Map<WeaponId, double>.unmodifiable(damageByWeapon),
    totalDamage: totalDamage,
    dps: elapsed > 0 ? totalDamage / elapsed : 0.0,
    averageEnemySurvivalSeconds: killedEnemies > 0
        ? totalEnemySurvivalSeconds / killedEnemies
        : 0.0,
    reactionTriggerCount: reactionEngine.totalTriggers,
    fusionActivationCount: payloadDispatcher.totalActivations,
    mutationMetrics: hiveEngine.effectivenessMetrics,
  );
}

DraftCard _chooseCard({
  required List<DraftCard> offer,
  required Map<int, _SimTurret> turrets,
  required _DraftStrategy strategy,
}) {
  if (strategy == _DraftStrategy.optimalCounter) {
    final fusion = offer.where((c) => c.isGoldFusion).firstOrNull;
    if (fusion != null) {
      return fusion;
    }
    final counter = offer.where((c) => c.isCounterSlot).firstOrNull;
    if (counter != null) {
      return counter;
    }
    final equippedElements = turrets.values
        .map((t) => WeaponCatalog.definitionFor(t.weaponId).element)
        .toSet();
    final diverseNew = offer
        .where(
          (c) =>
              c.kind == DraftCardKind.newTurret &&
              !equippedElements.contains(c.element),
        )
        .firstOrNull;
    if (diverseNew != null) {
      return diverseNew;
    }
    final upgrade = offer
        .where((c) => c.kind == DraftCardKind.weaponUpgrade)
        .firstOrNull;
    if (upgrade != null) {
      return upgrade;
    }
    return offer.first;
  }

  // Stubborn sub-optimal strategy: avoids Gold Fusions & Slot 1 mutation counters.
  final nonCounter = offer
      .where(
        (c) =>
            !c.isCounterSlot &&
            !c.isGoldFusion &&
            c.kind == DraftCardKind.guardianAmmo,
      )
      .firstOrNull;
  return nonCounter ?? offer.last;
}

PlayerProfile _spendRewardsOptimally(PlayerProfile source) {
  var p = source;
  // Unlock priority Chips first when affordable.
  for (final chip in const <ChipId>[
    ChipId.turretStart,
    ChipId.bossKillHeal,
    ChipId.reactionAmplifier,
  ]) {
    if (!p.unlockedChips.contains(chip) && p.canAffordChip(chip)) {
      p = p.unlockChip(chip);
    }
  }
  // Unlock high-impact weapons when Blueprints are available.
  for (final weapon in const <WeaponId>[
    WeaponId.hyperRailgun,
    WeaponId.skyBarrage,
    WeaponId.focusBeam,
    WeaponId.stormSpire,
    WeaponId.hivePod,
  ]) {
    if (p.canUnlockWeapon(weapon)) {
      p = p.unlockWeapon(weapon);
    }
  }
  // Spend leftover Scrap evenly on permanent upgrades.
  var bought = true;
  while (bought) {
    bought = false;
    for (final id in const <PermanentUpgradeId>[
      PermanentUpgradeId.guardianDamage,
      PermanentUpgradeId.domeMaxHp,
      PermanentUpgradeId.shieldRegen,
      PermanentUpgradeId.startingRerolls,
    ]) {
      if (p.canAffordUpgrade(id)) {
        p = p.purchaseUpgrade(id);
        bought = true;
      }
    }
  }
  return p;
}

void main() {
  group('Headless Balance Simulation (Stages 1-10)', () {
    test('optimal counter-play clears Stage 1 with 0 upgrades and sweeps Stages 1-10 under Standard mutations', () {
      var profile = PlayerProfile.initial();

      for (var stage = 1; stage <= 10; stage++) {
        final sim = _simulateStage(
          stageNumber: stage,
          profile: profile,
          strategy: _DraftStrategy.optimalCounter,
          seed: 100 + stage,
        );

        expect(
          sim.nonFiniteEvents,
          equals(0),
          reason: 'Stage $stage produced NaN/Infinity damage or state',
        );
        expect(
          sim.peakActiveEnemies,
          lessThanOrEqualTo(60),
          reason: 'Stage $stage had runaway entity count',
        );
        expect(
          sim.elapsedSeconds,
          lessThan(360.0),
          reason: 'Stage $stage timed out',
        );
        expect(
          sim.outcome.isVictory,
          isTrue,
          reason:
              'Stage $stage failed under optimal counter-play (wave ${sim.outcome.waveReached}, scrap=${profile.scrap})',
        );

        profile = _spendRewardsOptimally(profile.applyRunOutcome(sim.outcome));
      }
    });

    test('sub-optimal runs retain 100% Scrap and afford meaningful upgrades within 1-2 failed attempts', () {
      var profile = PlayerProfile.initial();
      for (var stage = 1; stage <= 10; stage += 3) {
        final subOptimal = _simulateStage(
          stageNumber: stage,
          profile: profile,
          strategy: _DraftStrategy.stubbornSingleElement,
          seed: 500 + stage,
        );
        expect(subOptimal.nonFiniteEvents, equals(0));
        expect(subOptimal.peakActiveEnemies, lessThanOrEqualTo(60));

        // Even when sub-optimal fails early, 1-2 partial runs credit Scrap.
        profile = profile.applyRunOutcome(subOptimal.outcome);
        if (!subOptimal.outcome.isVictory) {
          final secondAttempt = _simulateStage(
            stageNumber: stage,
            profile: profile,
            strategy: _DraftStrategy.stubbornSingleElement,
            seed: 600 + stage,
          );
          profile = profile.applyRunOutcome(secondAttempt.outcome);
          expect(profile.scrap, greaterThanOrEqualTo(60));
          profile = _spendRewardsOptimally(profile);
        }

        final counterClear = _simulateStage(
          stageNumber: stage,
          profile: profile,
          strategy: _DraftStrategy.optimalCounter,
          seed: 700 + stage,
        );
        expect(
          counterClear.outcome.isVictory,
          isTrue,
          reason: 'Stage $stage should clear after 1-2 runs of Scrap upgrades',
        );
        profile = _spendRewardsOptimally(
          profile.applyRunOutcome(counterClear.outcome),
        );
      }
    });

    test('multi-build pair matrix maintains bounded DPS spread and active synergies across seeds', () {
      const pairs = <(WeaponId, WeaponId)>[
        (WeaponId.aeroShotgun, WeaponId.flamewheel),
        (WeaponId.hyperRailgun, WeaponId.teslaCoil),
        (WeaponId.skyBarrage, WeaponId.prismLaser),
        (WeaponId.stormSpire, WeaponId.hivePod),
        (WeaponId.focusBeam, WeaponId.gravityVortex),
      ];
      const seeds = <int>[1001, 1002, 1003];

      final meanDpsByPair = <double>[];
      for (final (weaponA, weaponB) in pairs) {
        var dpsSum = 0.0;
        var wins = 0;
        var totalReactions = 0;
        var totalFusions = 0;

        for (final seed in seeds) {
          final sim = _simulateStage(
            stageNumber: 1,
            profile: PlayerProfile.initial(),
            strategy: _DraftStrategy.optimalCounter,
            seed: seed,
            hiveConfig: const HiveConfig.standard(),
            startingLoadout: <int, ({WeaponId weaponId, int level})>{
              1: (weaponId: weaponA, level: 2),
              2: (weaponId: weaponB, level: 2),
            },
          );
          expect(sim.nonFiniteEvents, equals(0));
          expect(sim.totalDamage, greaterThan(0.0));
          expect(sim.dps, greaterThan(0.0));
          expect(sim.averageEnemySurvivalSeconds, greaterThan(0.0));
          expect(sim.reactionTriggerCount, greaterThan(0));
          expect(sim.fusionActivationCount, greaterThan(0));
          expect(sim.damageByWeapon[weaponA] ?? 0.0, greaterThan(0.0));
          expect(sim.damageByWeapon[weaponB] ?? 0.0, greaterThan(0.0));

          dpsSum += sim.dps;
          if (sim.outcome.isVictory) wins++;
          totalReactions += sim.reactionTriggerCount;
          totalFusions += sim.fusionActivationCount;
        }

        final meanDps = dpsSum / seeds.length;
        meanDpsByPair.add(meanDps);
        // Emit concise automated balance summary for verification logs.
        // ignore: avoid_print
        print(
          '[BALANCE] ${weaponA.name}+${weaponB.name}: '
          'win=$wins/${seeds.length} meanDPS=${meanDps.toStringAsFixed(1)} '
          'rx=${(totalReactions / seeds.length).toStringAsFixed(1)} '
          'fus=${(totalFusions / seeds.length).toStringAsFixed(1)}',
        );
      }

      final minDps = meanDpsByPair.reduce(math.min);
      final maxDps = meanDpsByPair.reduce(math.max);
      expect(
        maxDps / minDps,
        lessThan(3.5),
        reason: 'Build DPS outlier spread too wide: min=$minDps, max=$maxDps',
      );
    });

    test('4-preset progression (off, mild, standard, ruthless) scales mutation adaptation safely', () {
      final configs = <HiveConfig>[
        const HiveConfig.off(),
        const HiveConfig.mild(),
        const HiveConfig.standard(),
        const HiveConfig.ruthless(),
      ];

      final results = <HiveDifficultyPreset, _SimResult>{};
      for (final cfg in configs) {
        final sim = _simulateStage(
          stageNumber: 1,
          profile: PlayerProfile.initial(),
          strategy: _DraftStrategy.optimalCounter,
          seed: 777,
          hiveConfig: cfg,
        );
        expect(sim.nonFiniteEvents, equals(0));
        expect(sim.totalDamage, greaterThan(0.0));
        results[cfg.preset] = sim;
      }

      final off = results[HiveDifficultyPreset.off]!;
      final mild = results[HiveDifficultyPreset.mild]!;
      final standard = results[HiveDifficultyPreset.standard]!;
      final ruthless = results[HiveDifficultyPreset.ruthless]!;

      expect(off.mutationMetrics.adaptationCount, equals(0));
      expect(mild.mutationMetrics.adaptationCount, greaterThanOrEqualTo(1));
      expect(standard.mutationMetrics.adaptationCount, greaterThanOrEqualTo(1));
      expect(ruthless.mutationMetrics.adaptationCount, greaterThanOrEqualTo(1));
      expect(
        ruthless.mutationMetrics.damageMitigated,
        greaterThanOrEqualTo(mild.mutationMetrics.damageMitigated),
      );
    });

    test('identical simulation seeds yield bit-identical combat metrics', () {
      final runA = _simulateStage(
        stageNumber: 1,
        profile: PlayerProfile.initial(),
        strategy: _DraftStrategy.optimalCounter,
        seed: 2026,
      );
      final runB = _simulateStage(
        stageNumber: 1,
        profile: PlayerProfile.initial(),
        strategy: _DraftStrategy.optimalCounter,
        seed: 2026,
      );

      expect(runA.outcome.isVictory, equals(runB.outcome.isVictory));
      expect(runA.outcome.waveReached, equals(runB.outcome.waveReached));
      expect(
        runA.outcome.enemiesDefeated,
        equals(runB.outcome.enemiesDefeated),
      );
      expect(runA.hitCount, equals(runB.hitCount));
      expect(runA.reactionTriggerCount, equals(runB.reactionTriggerCount));
      expect(runA.fusionActivationCount, equals(runB.fusionActivationCount));
      expect(runA.totalDamage, equals(runB.totalDamage));
      expect(runA.elapsedSeconds, equals(runB.elapsedSeconds));
    });
  });
}
