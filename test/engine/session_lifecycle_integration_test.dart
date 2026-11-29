import 'dart:convert';
import 'dart:io';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/local_json_save_repository.dart';
import 'package:galaxy_mutate/data/save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/domain/hive/hive_config.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';
import 'package:material_ui/material_ui.dart';

class _FailingWriteRepository implements SaveRepository {
  @override
  bool get persistsToDisk => true;

  @override
  Future<PlayerProfile> loadProfile() async => PlayerProfile.initial();

  @override
  Future<void> saveProfile(PlayerProfile profile) async {
    throw const SaveStorageException('Simulated read-only filesystem');
  }

  @override
  Future<void> resetProfile() async {
    throw const SaveStorageException('Simulated read-only filesystem');
  }
}

class _MemorySaveRepository implements SaveRepository {
  String? _encoded;

  @override
  bool get persistsToDisk => true;

  @override
  Future<PlayerProfile> loadProfile() async {
    if (_encoded == null) {
      return PlayerProfile.initial();
    }
    final raw = jsonDecode(_encoded!) as Map<String, Object?>;
    return PlayerProfile.fromJson(raw);
  }

  @override
  Future<void> saveProfile(PlayerProfile profile) async {
    _encoded = jsonEncode(profile.toJson());
  }

  @override
  Future<void> resetProfile() async {
    _encoded = null;
  }
}

void main() {
  group('Session, Restart & Widget Lifecycle Integration Tests', () {
    late Directory tempDir;
    late LocalJsonSaveRepository diskRepo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('aegis_integ_test_');
      diskRepo = LocalJsonSaveRepository(
        directoryProvider: () async => tempDir,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWithGame<AegisHiveGame>(
      'persists real run outcomes to disk while keeping God Mode completely isolated',
      () => AegisHiveGame(
        autoStartWaves: false,
        autoOpenDraftOnLevelUp: false,
        randomSeed: 77,
        initialLoadout: const <int, ({WeaponId weaponId, int level})>{
          1: (weaponId: WeaponId.aeroShotgun, level: 2),
          2: (weaponId: WeaponId.flamewheel, level: 2),
        },
      ),
      (game) async {
        final session = SessionController(diskRepository: diskRepo);
        await session.initialize();
        await game.ready();

        // Discover fusion & score a real kill, then let dome fall to finish run.
        final foe = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 225,
          y: 340,
          hpMultiplier: 0.2,
        );
        await game.ready();
        game.processEnemyHit(
          foe,
          DamageRequest(
            targetEnemyId: foe.enemyId,
            baseDamage: 120.0,
            element: ElementType.kinetic,
            sourceWeaponId: WeaponId.aeroShotgun,
            recursionDepth: 0,
            targetX: 225.0,
            targetY: 340.0,
          ),
        );
        game.applyDirectDomeDamage(2000.0);
        final realOutcome = game.latestRunOutcome.value!;
        await session.recordRunOutcome(realOutcome);

        final expectedScrap = session.profile.scrap;
        final expectedFusions = session.profile.discoveredFusions;
        expect(expectedScrap, greaterThan(0));
        expect(
          expectedFusions,
          contains(WeaponPairKey(WeaponId.aeroShotgun, WeaponId.flamewheel)),
        );

        // Fresh reload verifies disk durability.
        final reloaded = SessionController(diskRepository: diskRepo);
        await reloaded.initialize();
        expect(reloaded.profile.scrap, equals(expectedScrap));
        expect(reloaded.profile.discoveredFusions, equals(expectedFusions));

        final saveFile = await diskRepo.resolveSaveFile();
        final diskBeforeGod = await saveFile.readAsString();

        // God Mode activity must never mutate production profile or disk JSON.
        await reloaded.enterGodMode();
        expect(reloaded.isGodMode, isTrue);
        await reloaded.recordComboDiscovery(
          WeaponPairKey(WeaponId.teslaCoil, WeaponId.prismLaser),
        );
        await reloaded.updateHiveConfig(const HiveConfig.ruthless());
        await reloaded.recordRunOutcome(realOutcome);

        final diskDuringGod = await saveFile.readAsString();
        expect(diskDuringGod, equals(diskBeforeGod));

        await reloaded.exitGodMode();
        expect(reloaded.isGodMode, isFalse);
        expect(reloaded.profile.scrap, equals(expectedScrap));
        expect(reloaded.profile.discoveredFusions, equals(expectedFusions));
        expect(
          jsonDecode(await saveFile.readAsString()),
          equals(jsonDecode(diskBeforeGod)),
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'supports 5 consecutive restartRun() cycles with clean pool & state resets',
      () => AegisHiveGame(
        autoStartWaves: false,
        autoOpenDraftOnLevelUp: false,
        randomSeed: 31,
        initialLoadout: const <int, ({WeaponId weaponId, int level})>{
          1: (weaponId: WeaponId.aeroShotgun, level: 2),
          2: (weaponId: WeaponId.flamewheel, level: 2),
        },
      ),
      (game) async {
        await game.ready();

        int? firstRunHits;
        for (var cycle = 0; cycle < 5; cycle++) {
          for (var j = 0; j < 3; j++) {
            game.spawnEnemy(
              archetype: EnemyArchetype.bruiser,
              x: 150.0 + j * 70.0,
              y: 260.0,
              hpMultiplier: 3.0,
            );
          }
          await game.ready();

          for (var tick = 0; tick < 12; tick++) {
            game.update(0.05);
          }

          firstRunHits ??= game.payloadDispatcher.totalActivations;
          expect(
            game.payloadDispatcher.totalActivations,
            equals(firstRunHits),
            reason: 'Restart cycle $cycle diverged deterministically',
          );

          game.restartRun();
          await game.ready();

          expect(game.activeEnemies, isEmpty);
          expect(game.projectilePool.activeCount, equals(0));
          expect(game.particlePool.activeCount, equals(0));
          expect(game.floatingCalloutPool.activeCount, equals(0));
          expect(game.runState.status, equals(RunStatus.active));
          expect(game.runState.currentWave, equals(1));
          expect(game.runState.domeHp, equals(game.runState.domeMaxHp));
          expect(game.reactionEngine.totalTriggers, equals(0));
          expect(game.payloadDispatcher.totalActivations, equals(0));
        }
      },
    );

    testWidgets(
      'auto-pauses CombatScreen on AppLifecycleState.paused and toggles DevPerformanceOverlay cleanly',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(450, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final session = SessionController(
          diskRepository: _MemorySaveRepository(),
        );
        await session.initialize();
        await session.enterGodMode();

        late AegisHiveGame activeGame;
        await tester.pumpWidget(
          AegisHiveApp(
            sessionController: session,
            gameFactory: () => activeGame = AegisHiveGame(
              autoStartWaves: false,
              autoOpenDraftOnLevelUp: false,
              isGodModeSession: true,
              enablePerformanceMonitor: true,
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('hub_deploy_btn')));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.byKey(const Key('combat_arena_viewport')), findsOneWidget);
        expect(activeGame.runState.isPaused, isFalse);

        // Toggle dev performance overlay on inside God Mode and flush a sample window.
        await tester.tap(find.byKey(const Key('lab_btn_perf')));
        await tester.pump();
        activeGame.update(0.30);
        await tester.pump();
        expect(
          find.byKey(const Key('dev_performance_overlay')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Background lifecycle pauses simulation cleanly.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(activeGame.runState.isPaused, isTrue);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CommandHubScreen surfaces dismissible hub_storage_warning when storage write fails',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(450, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final session = SessionController(
          diskRepository: _FailingWriteRepository(),
        );
        await session.initialize();

        await tester.pumpWidget(AegisHiveApp(sessionController: session));
        await tester.pump();
        expect(find.byKey(const Key('hub_storage_warning')), findsNothing);

        await session.updateHiveConfig(const HiveConfig.mild());
        await tester.pump();
        expect(session.lastStorageError, isNotNull);
        expect(find.byKey(const Key('hub_storage_warning')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pump();
        expect(session.lastStorageError, isNull);
        expect(find.byKey(const Key('hub_storage_warning')), findsNothing);
      },
    );
  });
}
