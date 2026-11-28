import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/target_priority.dart';
import 'package:galaxy_mutate/domain/combat/target_selector.dart';

void main() {
  group('TargetSelector', () {
    const farBoss = TargetCandidate(
      id: 'boss_1',
      x: 225,
      y: 120,
      hp: 400,
      maxHp: 400,
      archetype: EnemyArchetype.stageBoss,
    );
    const midMiniBoss = TargetCandidate(
      id: 'mini_1',
      x: 225,
      y: 260,
      hp: 200,
      maxHp: 260,
      archetype: EnemyArchetype.miniBoss,
    );
    const nearSwarmer = TargetCandidate(
      id: 'swarmer_1',
      x: 225,
      y: 520,
      hp: 24,
      maxHp: 24,
      archetype: EnemyArchetype.swarmer,
    );
    const mutatedBruiser = TargetCandidate(
      id: 'bruiser_1',
      x: 160,
      y: 340,
      hp: 70,
      maxHp: 78,
      archetype: EnemyArchetype.bruiser,
      isMutated: true,
    );
    const lowHpFlanker = TargetCandidate(
      id: 'flanker_1',
      x: 120,
      y: 300,
      hp: 6,
      maxHp: 30,
      archetype: EnemyArchetype.flanker,
    );
    const cloakedEnemy = TargetCandidate(
      id: 'cloaked_1',
      x: 225,
      y: 620,
      hp: 3,
      maxHp: 30,
      archetype: EnemyArchetype.flanker,
      isTargetable: false,
    );
    const deadEnemy = TargetCandidate(
      id: 'dead_1',
      x: 225,
      y: 640,
      hp: 0,
      maxHp: 24,
      archetype: EnemyArchetype.swarmer,
    );

    final allCandidates = <TargetCandidate>[
      farBoss,
      midMiniBoss,
      nearSwarmer,
      mutatedBruiser,
      lowHpFlanker,
      cloakedEnemy,
      deadEnemy,
    ];

    test('filters out dead and untargetable candidates', () {
      final chosen = TargetSelector.selectTarget(
        candidates: const <TargetCandidate>[cloakedEnemy, deadEnemy],
        priority: TargetPriority.nearest,
      );
      expect(chosen, isNull);
    });

    test('selects closest to dome under nearest priority', () {
      final chosen = TargetSelector.selectTarget(
        candidates: allCandidates,
        priority: TargetPriority.nearest,
      );
      expect(chosen?.id, equals(nearSwarmer.id));
    });

    test('ranks stageBoss above miniBoss and regular enemies under boss', () {
      final chosen = TargetSelector.selectTarget(
        candidates: allCandidates,
        priority: TargetPriority.boss,
      );
      expect(chosen?.id, equals(farBoss.id));
    });

    test('prefers mutated enemies under mutated priority', () {
      final chosen = TargetSelector.selectTarget(
        candidates: allCandidates,
        priority: TargetPriority.mutated,
      );
      expect(chosen?.id, equals(mutatedBruiser.id));
    });

    test('prefers lowest HP enemy under lowestHp priority', () {
      final chosen = TargetSelector.selectTarget(
        candidates: allCandidates,
        priority: TargetPriority.lowestHp,
      );
      expect(chosen?.id, equals(lowHpFlanker.id));
    });

    test(
      'honors Force Focus override and falls back when focus target dies',
      () {
        final forced = TargetSelector.selectTarget(
          candidates: allCandidates,
          priority: TargetPriority.nearest,
          forcedTargetId: farBoss.id,
        );
        expect(forced?.id, equals(farBoss.id));

        final fallback = TargetSelector.selectTarget(
          candidates: allCandidates,
          priority: TargetPriority.nearest,
          forcedTargetId: deadEnemy.id,
        );
        expect(fallback?.id, equals(nearSwarmer.id));
      },
    );

    test('TargetPriority.next cycles cleanly through all modes', () {
      expect(TargetPriority.nearest.next(), equals(TargetPriority.boss));
      expect(TargetPriority.boss.next(), equals(TargetPriority.mutated));
      expect(TargetPriority.mutated.next(), equals(TargetPriority.lowestHp));
      expect(TargetPriority.lowestHp.next(), equals(TargetPriority.nearest));
    });
  });
}
