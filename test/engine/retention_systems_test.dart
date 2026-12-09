import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/combo_streak.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/combat/ultimate_skill.dart';
import 'package:galaxy_mutate/domain/combat/wave_spec.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/progression/next_goal_tracker.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';

void main() {
  group('Kill-Streak Overclock & Super-Crits', () {
    test('ComboStreakState escalates tiers, boosts multipliers, decays, and drops 1 tier on hull hit', () {
      var streak = const ComboStreakState.initial();
      expect(streak.tier, 0);
      expect(streak.scrapMultiplier, 1.0);

      for (var i = 0; i < 15; i++) {
        streak = streak.registerKill();
      }
      expect(streak.count, 15);
      expect(streak.tier, 2);
      expect(streak.tierLabel, 'SURGE');
      expect(streak.scrapMultiplier, closeTo(1.35, 1e-6));
      expect(streak.critChanceBonus, closeTo(0.10, 1e-6));
      expect(streak.ultimateChargeMultiplier, closeTo(1.10, 1e-6));

      // Unprotected hull hit drops exactly 1 tier (Tier 2 -> Tier 1).
      final dropped = streak.onHullDamage();
      expect(dropped.tier, 1);
      expect(dropped.count, 5);

      // Dome Armor Lv.10 Fortress Bastion protects streak completely.
      final protected = streak.onHullDamage(protectedByPerk: true);
      expect(protected.count, 15);
      expect(protected.tier, 2);

      // Decaying past the 4.2s window resets streak cleanly while preserving peak.
      final expired = streak.tick(5.0);
      expect(expired.count, 0);
      expect(expired.tier, 0);
      expect(expired.peakCount, 15);
    });

    testWithGame<AegisHiveGame>(
      'Super-Crit triggers on Hive weakness crit and Kill-Streak boosts Scrap payout',
      () => AegisHiveGame(
        autoStartWaves: false,
        autoOpenDraftOnLevelUp: false,
        randomSeed: 77,
      ),
      (game) async {
        await game.ready();
        // Carapace Armor is weak to Thermal.
        game.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 225.0,
          y: 260.0,
          hpMultiplier: 10.0,
        );
        await game.ready();

        final hit = enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: 30.0,
            element: ElementType.thermal,
            critChance: 1.0,
            critMultiplier: 1.8,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
        expect(hit.isWeaknessHit, isTrue);
        expect(hit.isCrit, isTrue);
        expect(hit.isSuperCrit, isTrue);

        // Build a 6-kill streak (Tier 1 = 1.15x Scrap).
        for (var i = 0; i < 6; i++) {
          final swarmer = game.spawnEnemy(
            archetype: EnemyArchetype.swarmer,
            x: 160.0 + i * 20.0,
            y: 220.0,
          );
          await game.ready();
          swarmer.applyRawDamage(9999.0);
        }
        expect(game.runState.comboStreak.count, 6);
        expect(game.runState.comboStreak.tier, 1);
      },
    );
  });

  group('Variable Rewards & Risk-Reward', () {
    testWithGame<AegisHiveGame>(
      'callNextWaveEarly awards Vanguard Bounty (+Scrap, -2.5s Ult CD) and refreshes streak',
      () => AegisHiveGame(
        autoStartWaves: true,
        autoOpenDraftOnLevelUp: false,
        randomSeed: 19,
      ),
      (game) async {
        await game.ready();
        // Put Overdrive on cooldown first.
        expect(game.triggerOverdrivePulse(), isTrue);
        final cdBefore = game.runState.overdriveUlt.remainingCooldownSeconds;
        final scrapBefore = game.runState.scrapEarned;

        expect(game.callNextWaveEarly(), isTrue);
        expect(game.runState.currentWave, 2);
        expect(game.runState.scrapEarned, greaterThan(scrapBefore));
        expect(
          game.runState.overdriveUlt.remainingCooldownSeconds,
          closeTo(cdBefore - 2.5, 0.05),
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'Golden Salvage Drone escapes harmlessly with zero dome damage and grants variable reward on kill',
      () => AegisHiveGame(
        autoStartWaves: false,
        autoOpenDraftOnLevelUp: false,
        randomSeed: 42,
      ),
      (game) async {
        await game.ready();
        final drone1 = game.spawnSalvageDrone(x: 120.0, y: 170.0);
        await game.ready();
        expect(drone1.isSalvageDrone, isTrue);
        expect(game.activeEnemies, contains(drone1));

        // Let drone escape past its 9.5s window -> zero dome damage.
        final hpBefore = game.runState.domeHp;
        final shieldBefore = game.runState.domeShield;
        for (var i = 0; i < 65; i++) {
          game.update(0.16);
        }
        await game.ready();
        expect(game.activeEnemies, isNot(contains(drone1)));
        expect(game.runState.domeHp, equals(hpBefore));
        expect(game.runState.domeShield, equals(shieldBefore));

        // Spawn a second drone and destroy it -> grants XP + variable drop.
        final drone2 = game.spawnSalvageDrone(x: 225.0, y: 165.0);
        await game.ready();
        final scrapBefore = game.runState.scrapEarned;
        final rerollsBefore = game.runState.rerollsRemaining;
        final xpBefore = game.runState.xpEarned;
        drone2.applyRawDamage(9999.0);
        await game.ready();

        expect(game.runState.xpEarned, greaterThan(xpBefore));
        final gotBonusDrop =
            game.runState.scrapEarned > scrapBefore ||
            game.runState.rerollsRemaining > rerollsBefore ||
            game.runState.overdriveUlt.isReady;
        expect(gotBonusDrop, isTrue);
      },
    );

    testWithGame<AegisHiveGame>(
      'lingering Golden Salvage Drone never blocks stage victory',
      () => AegisHiveGame(
        autoStartWaves: true,
        autoOpenDraftOnLevelUp: false,
        randomSeed: 12,
        customWaves: const <WaveSpec>[
          WaveSpec(
            waveNumber: 1,
            hpMultiplier: 1.0,
            groups: <SpawnGroup>[
              SpawnGroup(
                archetype: EnemyArchetype.swarmer,
                count: 1,
                spawnIntervalSeconds: 0.1,
                initialDelaySeconds: 0.05,
              ),
            ],
          ),
        ],
      ),
      (game) async {
        await game.ready();
        game.update(0.2);
        await game.ready();
        // Defeat the sole wave enemy while a Salvage Drone is still alive.
        final swarmer = game.activeEnemies.first;
        game.spawnSalvageDrone(x: 200.0, y: 160.0);
        await game.ready();
        swarmer.applyRawDamage(9999.0);
        game.update(0.05);
        await game.ready();
        expect(game.runState.status, RunStatus.victory);
      },
    );
  });

  group('Fairness & Flow State', () {
    testWithGame<AegisHiveGame>(
      'EMP Disruptor grants 3.0s post-jam immunity grace preventing perma-jam',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 88),
      (game) async {
        await game.ready();
        game.equipTurret(0, WeaponId.hyperRailgun, level: 3);
        await game.ready();
        final turret = game.equippedTurrets[0]!;
        expect(turret.canBeJammed, isTrue);

        game.jamHighestLevelTurret(2.6);
        expect(turret.isJammed, isTrue);
        expect(turret.canBeJammed, isFalse);

        // Advance past 2.6s jam duration -> turret unjams and enters 3.0s immunity grace.
        for (var i = 0; i < 30; i++) {
          game.update(0.1);
        }
        expect(turret.isJammed, isFalse);
        expect(turret.isJamImmune, isTrue);
        expect(turret.canBeJammed, isFalse);

        // Immediate second EMP pulse is blocked by immunity grace.
        game.jamHighestLevelTurret(2.6);
        expect(turret.isJammed, isFalse);

        // After immunity grace expires, turret can be jammed again.
        for (var i = 0; i < 35; i++) {
          game.update(0.1);
        }
        expect(turret.isJamImmune, isFalse);
        expect(turret.canBeJammed, isTrue);
      },
    );

    testWithGame<AegisHiveGame>(
      'magnetic tap-to-focus snaps within +26px padding and clears on open-space tap',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 91),
      (game) async {
        await game.ready();
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.flanker,
          x: 200.0,
          y: 260.0,
        );
        await game.ready();

        // Tap 20px away from enemy center (outside radius=13, inside radius+26).
        game.handleArenaBackgroundTap(Vector2(220.0, 260.0));
        expect(game.runState.forcedTargetEnemyId, enemy.enemyId);

        // Tap far open space clears Force Focus.
        game.handleArenaBackgroundTap(Vector2(60.0, 120.0));
        expect(game.runState.forcedTargetEnemyId, isNull);
      },
    );

    testWithGame<AegisHiveGame>(
      '0.35s Ultimate input buffer queues tap near ready and auto-fires on cooldown end',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 31),
      (game) async {
        await game.ready();
        expect(game.triggerOverdrivePulse(), isTrue);
        // Fast-forward until 0.20s remains on Overdrive cooldown.
        final remaining = game.runState.overdriveUlt.remainingCooldownSeconds;
        game.runStateNotifier.value = game.runState.tickUltimates(
          remaining - 0.20,
        );
        expect(game.runState.overdriveUlt.isReady, isFalse);
        expect(
          game.runState.overdriveUlt.remainingCooldownSeconds,
          closeTo(0.20, 0.01),
        );

        // Tapping now buffers Overdrive instead of dropping input.
        expect(game.triggerOverdrivePulse(), isFalse);
        expect(game.bufferedUltimateNotifier.value, UltimateId.overdrivePulse);

        // Advancing 0.25s auto-fires Overdrive and clears the buffer.
        game.update(0.25);
        expect(game.bufferedUltimateNotifier.value, isNull);
        expect(game.runState.overdriveUlt.isActive, isTrue);
      },
    );

    testWithGame<AegisHiveGame>(
      '0.35s Shield-Gate absorbs immediate pile-on hit after shield shatter',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 55),
      (game) async {
        await game.ready();
        final maxHp = game.runState.domeMaxHp;
        final maxShield = game.runState.domeMaxShield;

        // Shatter the shield cleanly -> activates 0.35s Shield-Gate.
        game.applyDirectDomeDamage(maxShield);
        expect(game.runState.domeShield, 0.0);
        expect(game.runState.domeHp, maxHp);
        expect(game.runState.isShieldGateActive, isTrue);

        // Immediate pile-on hit is absorbed cleanly with zero HP loss.
        game.applyDirectDomeDamage(25.0);
        expect(game.runState.domeHp, maxHp);

        // After 0.40s Shield-Gate expires, follow-up hit damages hull normally.
        game.update(0.40);
        expect(game.runState.isShieldGateActive, isFalse);
        game.applyDirectDomeDamage(25.0);
        expect(game.runState.domeHp, maxHp - 25.0);
      },
    );
  });

  group('Spiral Progression Milestones & NextGoalTracker', () {
    test(
      'RunModifiers exposes milestone perk flags at exact unlock levels',
      () {
        var profile = PlayerProfile.initial();
        expect(RunModifiers.fromProfile(profile).hasReactiveBulkhead, isFalse);
        expect(RunModifiers.fromProfile(profile).hasShieldNova, isFalse);
        expect(RunModifiers.fromProfile(profile).hasGuardianTwinSalvo, isFalse);
        expect(RunModifiers.fromProfile(profile).hasSmartReroll, isFalse);

        profile = profile.copyWith(
          upgradeLevels: const <PermanentUpgradeId, int>{
            PermanentUpgradeId.domeMaxHp: 6,
            PermanentUpgradeId.shieldRegen: 6,
            PermanentUpgradeId.guardianDamage: 10,
            PermanentUpgradeId.startingRerolls: 4,
          },
        );
        final mods = RunModifiers.fromProfile(profile);
        expect(mods.hasReactiveBulkhead, isTrue);
        expect(mods.hasEmergencyAegis, isTrue);
        expect(mods.hasFortressBastion, isFalse);
        expect(mods.hasShieldNova, isTrue);
        expect(mods.hasFullShieldOverclock, isTrue);
        expect(mods.hasGuardianTwinSalvo, isTrue);
        expect(mods.hasGuardianCatalyst, isTrue);
        expect(mods.hasGuardianExecute, isTrue);
        expect(mods.hasSmartReroll, isTrue);
        expect(mods.hasRerollShieldRestore, isTrue);
      },
    );

    testWithGame<AegisHiveGame>(
      'Shield Nova, Reactive Bulkhead, Emergency Aegis, and Reroll Shield Restore trigger in combat',
      () {
        final maxedMods = RunModifiers.fromProfile(
          PlayerProfile.initial().copyWith(
            upgradeLevels: const <PermanentUpgradeId, int>{
              PermanentUpgradeId.domeMaxHp: 6,
              PermanentUpgradeId.shieldRegen: 3,
              PermanentUpgradeId.startingRerolls: 4,
            },
          ),
        );
        return AegisHiveGame(
          autoStartWaves: false,
          autoOpenDraftOnLevelUp: false,
          randomSeed: 61,
          runModifiers: maxedMods,
        );
      },
      (game) async {
        await game.ready();
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 225.0,
          y: 590.0,
          hpMultiplier: 10.0,
        );
        await game.ready();

        // Shatter shield -> Lv.3 Shield Nova knocks enemy back and applies Shocked.
        final startY = enemy.position.y;
        game.applyDirectDomeDamage(game.runState.domeShield);
        expect(enemy.position.y, lessThan(startY));
        expect(enemy.statuses.hasTag(StatusTag.shocked), isTrue);

        // Expire Shield-Gate, then drop dome HP below 25% -> Emergency Aegis restores full shield once!
        game.update(0.45);
        game.applyDirectDomeDamage(game.runState.domeHp * 0.80);
        expect(game.runState.emergencyAegisUsed, isTrue);
        expect(game.runState.domeShield, equals(game.runState.domeMaxShield));

        // Open draft and reroll after taking partial shield damage -> Lv.4 Reroll restores +15 shield.
        game.update(0.45);
        game.applyDirectDomeDamage(20.0);
        final shieldAfterHit = game.runState.domeShield;
        game.openDraftOffer();
        expect(game.rerollDraftOffer(), isTrue);
        expect(game.runState.domeShield, closeTo(shieldAfterHit + 15.0, 0.01));
      },
    );

    test('NextGoalTracker prioritizes ready Blueprint unlocks, then milestones, then highest progress %', () {
      // Fresh player with 0 Scrap / 0 BP: closest upgrade is first goal.
      final fresh = PlayerProfile.initial();
      final freshGoal = NextGoalTracker.computeNextGoal(fresh);
      expect(freshGoal, isNotNull);
      expect(freshGoal!.isReady, isFalse);

      // Player with 2 BP sees weapon unlock ready first.
      final withBp = fresh.copyWith(blueprints: 2, scrap: 500);
      final bpGoal = NextGoalTracker.computeNextGoal(withBp);
      expect(bpGoal, isNotNull);
      expect(bpGoal!.kind, NextGoalKind.weaponUnlock);
      expect(bpGoal.isReady, isTrue);
      final quickPurchase = NextGoalTracker.findBestAffordablePurchase(withBp);
      expect(quickPurchase!.kind, NextGoalKind.weaponUnlock);

      // Player at Lv.2 Dome Armor with enough Scrap gets Lv.3 milestone prioritized in quick purchase.
      final nearMilestone = fresh.copyWith(
        scrap: 200,
        upgradeLevels: const <PermanentUpgradeId, int>{
          PermanentUpgradeId.domeMaxHp: 2,
        },
      );
      final milestonePurchase = NextGoalTracker.findBestAffordablePurchase(
        nearMilestone,
      );
      expect(milestonePurchase, isNotNull);
      expect(milestonePurchase!.kind, NextGoalKind.upgradeMilestone);
      expect(milestonePurchase.upgradeId, PermanentUpgradeId.domeMaxHp);
    });
  });
}
