import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/stage_director.dart';
import 'package:galaxy_mutate/domain/combat/wave_spec.dart';

void main() {
  group('StageWaveCatalog & StageDirector', () {
    test('builds 15 waves with mini-bosses on W5/W10 and boss on W15', () {
      final waves = StageWaveCatalog.buildStageWaves(stageNumber: 1);
      expect(waves, hasLength(15));
      expect(waves[4].hasMiniBoss, isTrue);
      expect(waves[9].hasMiniBoss, isTrue);
      expect(waves[14].hasStageBoss, isTrue);

      for (var i = 0; i < waves.length; i++) {
        expect(waves[i].waveNumber, equals(i + 1));
        expect(waves[i].totalEnemyCount, greaterThan(0));
      }
    });

    test('advances waves only after spawning finishes and enemies clear', () {
      final waves = <WaveSpec>[
        const WaveSpec(
          waveNumber: 1,
          hpMultiplier: 1.0,
          interWaveDelaySeconds: 1.0,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 2,
              spawnIntervalSeconds: 0.5,
              initialDelaySeconds: 0.0,
            ),
          ],
        ),
        const WaveSpec(
          waveNumber: 2,
          hpMultiplier: 1.1,
          interWaveDelaySeconds: 1.0,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.miniBoss,
              count: 1,
              spawnIntervalSeconds: 0.5,
              initialDelaySeconds: 0.0,
            ),
          ],
        ),
      ];

      final director = StageDirector(waves: waves, seed: 7);
      expect(director.currentWaveNumber, equals(1));

      // t=0.1s spawns first swarmer; second is scheduled at t=0.5s.
      final firstTick = director.update(0.1, activeEnemyCount: 0);
      expect(firstTick, hasLength(1));
      expect(director.isWaveSpawningComplete, isFalse);

      // t=0.6s spawns second swarmer.
      final secondTick = director.update(0.5, activeEnemyCount: 1);
      expect(secondTick, hasLength(1));
      expect(director.isWaveSpawningComplete, isTrue);

      // Cannot advance while activeEnemyCount > 0.
      director.update(2.0, activeEnemyCount: 1);
      expect(director.currentWaveNumber, equals(1));

      // Once active enemies hit 0, waits interWaveDelaySeconds then advances.
      director.update(0.5, activeEnemyCount: 0);
      expect(director.currentWaveNumber, equals(1));
      director.update(0.5, activeEnemyCount: 0);
      expect(director.currentWaveNumber, equals(2));

      // Spawn Wave 2 mini-boss and clear it to finish stage.
      final bossTick = director.update(0.1, activeEnemyCount: 0);
      expect(bossTick.single.archetype, equals(EnemyArchetype.miniBoss));
      expect(bossTick.single.normalizedX, equals(0.5));
      expect(director.isStageCompleted, isFalse);

      director.update(0.1, activeEnemyCount: 0);
      expect(director.isStageCompleted, isTrue);
    });

    test('completes full 15-wave stage deterministically when cleared', () {
      final director = StageDirector(
        waves: StageWaveCatalog.buildStageWaves(),
        seed: 123,
      );

      final spawnedPerWave = <int, List<EnemyArchetype>>{};
      var steps = 0;
      while (!director.isStageCompleted && steps < 5000) {
        steps++;
        final instructions = director.update(0.5, activeEnemyCount: 0);
        for (final item in instructions) {
          spawnedPerWave
              .putIfAbsent(item.waveNumber, () => <EnemyArchetype>[])
              .add(item.archetype);
          expect(item.normalizedX, inInclusiveRange(0.08, 0.92));
        }
      }

      expect(director.isStageCompleted, isTrue);
      expect(spawnedPerWave.keys, hasLength(15));
      expect(spawnedPerWave[5], contains(EnemyArchetype.miniBoss));
      expect(spawnedPerWave[10], contains(EnemyArchetype.miniBoss));
      expect(spawnedPerWave[15], contains(EnemyArchetype.stageBoss));
    });
  });
}
