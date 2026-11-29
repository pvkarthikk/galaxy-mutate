import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/arena_constants.dart';
import 'package:galaxy_mutate/domain/combat/damage_resolver.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/combat/wave_spec.dart';
import 'package:galaxy_mutate/domain/synergy/element_reaction.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_matrix.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/engine/vfx/pooled_particle_component.dart';
import 'package:galaxy_mutate/engine/vfx/pooled_projectile_component.dart';

void main() {
  group('Combat Engine Stability & Lifecycle (P0)', () {
    testWithGame<AegisHiveGame>(
      'guards dead enemies against duplicate hits, kills, telemetry, or reactions',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 12),
      (game) async {
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 225,
          y: 260,
        );
        await game.ready();

        final killHit = enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: 500.0,
            element: ElementType.thermal,
            sourceWeaponId: WeaponId.flamewheel,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
        expect(killHit.isKill, isTrue);
        expect(enemy.isDead, isTrue);
        expect(game.runState.enemiesDefeated, equals(1));
        final damageAfterKill = game.telemetryTracker.totalDamage;
        final scrapAfterKill = game.runState.scrapEarned;

        // Second hit against the same already-dead enemy must be a complete no-op.
        final duplicateHit = enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: 500.0,
            element: ElementType.kinetic,
            sourceWeaponId: WeaponId.aeroShotgun,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
        expect(duplicateHit.finalDamage, equals(0.0));
        expect(duplicateHit.isKill, isFalse);
        expect(duplicateHit.triggeredReactions, isEmpty);
        expect(game.runState.enemiesDefeated, equals(1));
        expect(game.runState.scrapEarned, equals(scrapAfterKill));
        expect(game.telemetryTracker.totalDamage, equals(damageAfterKill));

        // Direct onEnemyDefeated call cannot double-credit kills or scrap.
        game.onEnemyDefeated(enemy);
        expect(game.runState.enemiesDefeated, equals(1));
        expect(game.runState.scrapEarned, equals(scrapAfterKill));
      },
    );

    testWithGame<AegisHiveGame>(
      'records controlCoverage on simultaneous AoE kill before status cleanup',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 19),
      (game) async {
        await game.ready();
        for (var i = 0; i < 3; i++) {
          final e = game.spawnEnemy(
            archetype: EnemyArchetype.swarmer,
            x: 150.0 + i * 75.0,
            y: 350.0,
          );
          await game.ready();
          e.statuses.apply(
            const ActiveStatusEffect(
              tag: StatusTag.pulled,
              remainingSeconds: 4.0,
            ),
          );
        }

        final swept = game.triggerOrbitalSweep();
        expect(swept, isTrue);
        await game.ready();

        expect(game.activeEnemies, isEmpty);
        expect(game.runState.enemiesDefeated, equals(3));
        expect(game.telemetryTracker.controlCoverage, closeTo(1.0, 1e-6));
      },
    );

    test('caps per-hit reactions and sorts them deterministically', () {
      final statusesA = EnemyStatusContainer()
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.pulled, remainingSeconds: 3),
        )
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.marked, remainingSeconds: 3),
        )
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.burning, remainingSeconds: 3),
        )
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.shocked, remainingSeconds: 3),
        );

      final statusesB = EnemyStatusContainer()
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.shocked, remainingSeconds: 3),
        )
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.burning, remainingSeconds: 3),
        )
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.marked, remainingSeconds: 3),
        )
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.pulled, remainingSeconds: 3),
        );

      final resolverA = DamageResolver(reactionEngine: ElementReactionEngine());
      final resolverB = DamageResolver(reactionEngine: ElementReactionEngine());

      final hitA = resolverA.resolve(
        request: const DamageRequest(
          targetEnemyId: 'e1',
          baseDamage: 40.0,
          element: ElementType.kinetic,
        ),
        targetCurrentHp: 100.0,
        targetStatuses: statusesA,
        elapsedTimeSeconds: 2.0,
      );
      final hitB = resolverB.resolve(
        request: const DamageRequest(
          targetEnemyId: 'e1',
          baseDamage: 40.0,
          element: ElementType.kinetic,
        ),
        targetCurrentHp: 100.0,
        targetStatuses: statusesB,
        elapsedTimeSeconds: 2.0,
      );

      expect(
        hitA.triggeredReactions.length,
        equals(ElementReactionEngine.maxReactionsPerHit),
      );
      expect(
        hitA.triggeredReactions.map((r) => r.spec.id).toList(),
        equals(hitB.triggeredReactions.map((r) => r.spec.id).toList()),
      );
    });

    test(
      'caps per-hit fusion payloads deterministically and blocks recursion',
      () {
        final dispatcherA = PayloadDispatcher()
          ..activateFusion(WeaponId.aeroShotgun, WeaponId.gravityVortex)
          ..activateFusion(WeaponId.aeroShotgun, WeaponId.flamewheel)
          ..activateFusion(WeaponId.aeroShotgun, WeaponId.teslaCoil)
          ..activateFusion(WeaponId.aeroShotgun, WeaponId.prismLaser);
        final dispatcherB = PayloadDispatcher()
          ..activateFusion(WeaponId.aeroShotgun, WeaponId.prismLaser)
          ..activateFusion(WeaponId.aeroShotgun, WeaponId.teslaCoil)
          ..activateFusion(WeaponId.aeroShotgun, WeaponId.flamewheel)
          ..activateFusion(WeaponId.aeroShotgun, WeaponId.gravityVortex);

        const hit = HitEvent(
          targetEnemyId: 'e1',
          element: ElementType.kinetic,
          sourceWeaponId: WeaponId.aeroShotgun,
          rawDamage: 20.0,
          finalDamage: 20.0,
          isCrit: false,
          isKill: false,
          appliedTag: StatusTag.fractured,
          isReactionDamage: false,
          recursionDepth: 0,
          targetX: 100.0,
          targetY: 200.0,
        );

        final cmdsA = dispatcherA.onHitEvent(hit, elapsedTimeSeconds: 1.0);
        final cmdsB = dispatcherB.onHitEvent(hit, elapsedTimeSeconds: 1.0);
        expect(cmdsA.length, equals(PayloadDispatcher.maxPayloadsPerHit));
        expect(
          cmdsA.map((c) => c.payloadWeapon).toList(),
          equals(cmdsB.map((c) => c.payloadWeapon).toList()),
        );
        expect(cmdsA.every((c) => c.recursionDepth == 1), isTrue);

        // The 3 pairs that fired at 1.0s are now on cooldown; only the 4th
        // previously capped link triggers at 1.1s, then all 4 are blocked at 1.2s.
        final followup = dispatcherA.onHitEvent(hit, elapsedTimeSeconds: 1.1);
        expect(followup, hasLength(1));
        expect(followup.single.payloadWeapon, equals(WeaponId.gravityVortex));
        expect(dispatcherA.onHitEvent(hit, elapsedTimeSeconds: 1.2), isEmpty);
        const recursiveHit = HitEvent(
          targetEnemyId: 'e1',
          element: ElementType.thermal,
          sourceWeaponId: WeaponId.flamewheel,
          rawDamage: 12.0,
          finalDamage: 12.0,
          isCrit: false,
          isKill: false,
          appliedTag: null,
          isReactionDamage: false,
          recursionDepth: 1,
          targetX: 100.0,
          targetY: 200.0,
        );
        expect(
          dispatcherA.onHitEvent(recursiveHit, elapsedTimeSeconds: 5.0),
          isEmpty,
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'swept continuous collision prevents projectile tunneling at coarse 15 FPS dt',
      () => AegisHiveGame(
        autoStartWaves: false,
        initialLoadout: const <int, ({WeaponId weaponId, int level})>{
          1: (weaponId: WeaponId.aeroShotgun, level: 2),
        },
      ),
      (game) async {
        await game.ready();
        // Spawn a thin Swarmer along the center column and fire coarse 15 FPS steps.
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 225,
          y: 360,
          hpMultiplier: 20.0,
        );
        await game.ready();

        for (var i = 0; i < 15; i++) {
          game.update(1.0 / 15.0);
        }
        await game.ready();

        expect(enemy.currentHp, lessThan(enemy.maxHp));
      },
    );

    testWithGame<AegisHiveGame>(
      'removes in-flight projectiles immediately when owner turret is removed or swapped',
      () => AegisHiveGame(
        autoStartWaves: false,
        initialLoadout: const <int, ({WeaponId weaponId, int level})>{
          0: (weaponId: WeaponId.flamewheel, level: 2),
        },
      ),
      (game) async {
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.stageBoss,
          x: 225,
          y: 180,
          hpMultiplier: 50.0,
        );
        await game.ready();

        // Advance until Flamewheel has sawblades flying in the world.
        for (var i = 0; i < 20; i++) {
          game.update(0.05);
          if (game.world.children
              .whereType<WeaponProjectileComponent>()
              .isNotEmpty) {
            break;
          }
        }
        expect(
          game.world.children.whereType<WeaponProjectileComponent>(),
          isNotEmpty,
        );

        // Swap the weapon in slot 0 and step once -> old generation sawblades expire.
        game.equipTurret(0, WeaponId.teslaCoil, level: 2);
        enemy.position.y = 220;
        game.update(0.02);
        await game.ready();

        expect(
          game.world.children.whereType<WeaponProjectileComponent>(),
          isEmpty,
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'pausing freezes enemies, turret jam timers, and shield regen without drift',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        game.equipTurret(1, WeaponId.aeroShotgun, level: 2);
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 120,
          y: 160,
          hpMultiplier: 20.0,
        );
        await game.ready();

        game.applyDirectDomeDamage(20.0);
        game.equippedTurrets[1]!.jam(4.0);
        final shieldBeforePause = game.runState.domeShield;
        final enemyYBeforePause = enemy.position.y;

        game.setPaused(true);
        for (var i = 0; i < 60; i++) {
          game.update(0.1);
        }
        await game.ready();

        expect(enemy.position.y, equals(enemyYBeforePause));
        expect(game.runState.domeShield, equals(shieldBeforePause));
        expect(game.equippedTurrets[1]!.isJammed, isTrue);

        game.setPaused(false);
        game.update(0.5);
        await game.ready();

        expect(enemy.position.y, greaterThan(enemyYBeforePause));
      },
    );

    testWithGame<AegisHiveGame>(
      'Wave 15 defeat is never overwritten by StageCompleted victory in same tick',
      () => AegisHiveGame(randomSeed: 99),
      (game) async {
        await game.ready();
        // Fast-forward waves to near completion using an invincible dome first,
        // or drive StageDirector until isStageCompleted on final wave edge.
        // We test directly via a low-HP dome + last enemy hitting the dome on Wave 15!
        while (!game.stageDirector.isStageCompleted &&
            game.runState.status == RunStatus.active) {
          game.setGodShield(true);
          game.update(0.5);
          for (final e in List.of(game.activeEnemies)) {
            if (game.activeEnemies.length > 1 ||
                !game.stageDirector.isWaveSpawningComplete ||
                game.runState.currentWave < StageWaveCatalog.totalWaves) {
              e.applyHit(
                DamageRequest(
                  targetEnemyId: e.enemyId,
                  baseDamage: 99999.0,
                  element: ElementType.kinetic,
                  targetX: e.position.x,
                  targetY: e.position.y,
                ),
              );
            }
          }
          if (game.activeDraftOffer.value != null) {
            game.selectDraftCard(0);
          }
          if (game.runState.currentWave == StageWaveCatalog.totalWaves &&
              game.stageDirector.isWaveSpawningComplete &&
              game.activeEnemies.length == 1) {
            break;
          }
        }

        // Now drop dome to 1 HP and move final Wave-15 enemy right onto dome edge.
        game.setGodShield(false);
        game.applyDirectDomeDamage(
          game.runState.domeShield + game.runState.domeHp - 1.0,
        );
        expect(game.runState.domeHp, closeTo(1.0, 1e-6));

        final lastEnemy = game.activeEnemies.first;
        lastEnemy.position.setValues(
          ArenaConstants.centerX,
          ArenaConstants.domeTopY + 5.0,
        );
        game.update(0.05);
        await game.ready();

        expect(game.runState.status, equals(RunStatus.defeat));
        expect(game.latestRunOutcome.value?.isVictory, isFalse);
      },
    );

    test(
      'produces identical deterministic state under identical seeded inputs',
      () async {
        Future<
          ({
            double hp,
            double shield,
            int kills,
            int scrap,
            int wave,
            double dmg,
          })
        >
        runSeeded() async {
          final game = AegisHiveGame(
            randomSeed: 2026,
            autoOpenDraftOnLevelUp: false,
            initialLoadout: const <int, ({WeaponId weaponId, int level})>{
              1: (weaponId: WeaponId.aeroShotgun, level: 2),
              2: (weaponId: WeaponId.teslaCoil, level: 2),
            },
          );
          addTearDown(game.onRemove);
          game.onGameResize(Vector2(450, 800));
          await game.onLoad();
          await game.ready();

          for (var i = 0; i < 160; i++) {
            game.update(0.05);
          }
          await game.ready();

          return (
            hp: game.runState.domeHp,
            shield: game.runState.domeShield,
            kills: game.runState.enemiesDefeated,
            scrap: game.runState.scrapEarned,
            wave: game.runState.currentWave,
            dmg: game.telemetryTracker.totalDamage,
          );
        }

        final first = await runSeeded();
        final second = await runSeeded();
        expect(second.hp, closeTo(first.hp, 1e-9));
        expect(second.shield, closeTo(first.shield, 1e-9));
        expect(second.kills, equals(first.kills));
        expect(second.scrap, equals(first.scrap));
        expect(second.wave, equals(first.wave));
        expect(second.dmg, closeTo(first.dmg, 1e-9));
      },
    );

    testWithGame<AegisHiveGame>(
      'repeated restartRun cycles reset pools, components, and children cleanly',
      () => AegisHiveGame(
        autoStartWaves: false,
        randomSeed: 55,
        initialLoadout: const <int, ({WeaponId weaponId, int level})>{
          0: (weaponId: WeaponId.flamewheel, level: 2),
          1: (weaponId: WeaponId.teslaCoil, level: 2),
        },
      ),
      (game) async {
        await game.ready();
        for (var cycle = 0; cycle < 8; cycle++) {
          game.spawnEnemy(archetype: EnemyArchetype.bruiser, x: 225, y: 300);
          await game.ready();
          for (var step = 0; step < 12; step++) {
            game.update(0.05);
          }
          game.restartRun();
          await game.ready();

          expect(game.activeEnemies, isEmpty);
          expect(game.runState.currentWave, equals(1));
          expect(game.runState.enemiesDefeated, equals(0));
          expect(game.equippedTurrets, hasLength(2));
          expect(
            game.world.children.whereType<SparkParticleComponent>(),
            isEmpty,
          );
        }
      },
    );
  });
}
