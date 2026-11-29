import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/local_json_save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/stage_director.dart';
import 'package:galaxy_mutate/domain/combat/wave_spec.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';

void main() {
  group('User Swarm & Wave Control (Domain & Persistence)', () {
    test('SwarmWaveConfig presets, clamping, equality, and JSON sanitization behave cleanly', () {
      const light = SwarmWaveConfig.light();
      const standard = SwarmWaveConfig.standard();
      const heavy = SwarmWaveConfig.heavy();
      const chaos = SwarmWaveConfig.chaos();

      expect(light.swarmDensityMultiplier, equals(0.5));
      expect(standard.swarmDensityMultiplier, equals(1.0));
      expect(heavy.swarmDensityMultiplier, equals(1.5));
      expect(chaos.swarmDensityMultiplier, equals(2.5));
      expect(chaos.maxSimultaneousEnemies, equals(120));

      final clamped = SwarmWaveConfig.clamped(
        swarmDensityMultiplier: double.nan,
        maxSimultaneousEnemies: 999,
        spawnPaceMultiplier: -4.0,
      );
      expect(clamped.swarmDensityMultiplier, equals(1.0));
      expect(clamped.maxSimultaneousEnemies, equals(120));
      expect(clamped.spawnPaceMultiplier, equals(0.5));

      final parsedBad = SwarmWaveConfig.fromJson(<String, Object?>{
        'swarmDensityMultiplier': 'fast',
        'maxSimultaneousEnemies': -20,
        'spawnPaceMultiplier': double.infinity,
      });
      expect(parsedBad.swarmDensityMultiplier, equals(1.0));
      expect(parsedBad.maxSimultaneousEnemies, equals(10));
      expect(parsedBad.spawnPaceMultiplier, equals(1.0));

      final roundTrip = SwarmWaveConfig.fromJson(heavy.toJson());
      expect(roundTrip, equals(heavy));
    });

    test('StageWaveCatalog scales non-boss counts and intervals while preserving boss counts', () {
      final lightEst = StageWaveCatalog.estimateTotalEnemies(
        stageNumber: 1,
        swarmConfig: const SwarmWaveConfig.light(),
      );
      final stdEst = StageWaveCatalog.estimateTotalEnemies(
        stageNumber: 1,
        swarmConfig: const SwarmWaveConfig.standard(),
      );
      final heavyEst = StageWaveCatalog.estimateTotalEnemies(
        stageNumber: 1,
        swarmConfig: const SwarmWaveConfig.heavy(),
      );
      final chaosEst = StageWaveCatalog.estimateTotalEnemies(
        stageNumber: 1,
        swarmConfig: const SwarmWaveConfig.chaos(),
      );

      expect(lightEst, lessThan(stdEst));
      expect(stdEst, lessThan(heavyEst));
      expect(heavyEst, lessThan(chaosEst));

      final chaosWaves = StageWaveCatalog.buildStageWaves(
        stageNumber: 1,
        swarmConfig: const SwarmWaveConfig.chaos(),
      );
      final wave5 = chaosWaves[4];
      final wave15 = chaosWaves[14];
      expect(
        wave5.groups
            .where((g) => g.archetype == EnemyArchetype.miniBoss)
            .single
            .count,
        equals(1),
      );
      expect(
        wave15.groups
            .where((g) => g.archetype == EnemyArchetype.stageBoss)
            .single
            .count,
        equals(1),
      );
      for (final w in chaosWaves) {
        for (final g in w.groups) {
          expect(g.spawnIntervalSeconds, greaterThanOrEqualTo(0.15));
        }
      }
    });

    test('StageDirector supports callNextWaveEarly() and live updateLiveSwarmConfig()', () {
      final director = StageDirector(
        waves: StageWaveCatalog.buildStageWaves(
          stageNumber: 1,
          swarmConfig: const SwarmWaveConfig.standard(),
        ),
        seed: 9,
        waveBuilder: (cfg) =>
            StageWaveCatalog.buildStageWaves(stageNumber: 1, swarmConfig: cfg),
      );

      expect(director.currentWaveNumber, equals(1));
      expect(director.canCallNextWaveEarly, isTrue);

      expect(director.callNextWaveEarly(), isTrue);
      expect(director.currentWaveNumber, equals(2));

      final wave2CountBefore = director.currentWave.totalEnemyCount;
      director.updateLiveSwarmConfig(const SwarmWaveConfig.chaos());
      expect(director.currentWaveNumber, equals(2));
      expect(
        director.currentWave.totalEnemyCount,
        greaterThan(wave2CountBefore),
      );

      while (director.canCallNextWaveEarly) {
        expect(director.callNextWaveEarly(), isTrue);
      }
      expect(director.currentWaveNumber, equals(15));
      expect(director.callNextWaveEarly(), isFalse);
    });

    test(
      'SessionController persists SwarmWaveConfig cleanly across disk reload',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'aegis_swarm_cfg_test_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
        final repo = LocalJsonSaveRepository(
          directoryProvider: () async => tempDir,
        );

        final session = SessionController(diskRepository: repo);
        await session.initialize();
        const customSwarm = SwarmWaveConfig.heavy();
        await session.updateSwarmConfig(customSwarm);
        expect(session.profile.swarmConfig, equals(customSwarm));

        final reloaded = SessionController(diskRepository: repo);
        await reloaded.initialize();
        expect(reloaded.profile.swarmConfig, equals(customSwarm));

        final parsedDefault = PlayerProfile.fromJson(<String, Object?>{
          'schemaVersion': PlayerProfile.currentSchemaVersion,
        });
        expect(
          parsedDefault.swarmConfig,
          equals(const SwarmWaveConfig.standard()),
        );
      },
    );
  });
}
