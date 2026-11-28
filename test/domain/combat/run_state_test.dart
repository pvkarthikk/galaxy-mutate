import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/domain/combat/target_priority.dart';

void main() {
  group('RunState', () {
    test('absorbs damage with shield first then overflows to HP', () {
      var state = RunState.initial(domeMaxHp: 100, domeMaxShield: 40);

      state = state.applyDomeDamage(25);
      expect(state.domeShield, equals(15));
      expect(state.domeHp, equals(100));
      expect(state.timeSinceLastHitSeconds, equals(0));
      expect(state.status, equals(RunStatus.active));

      state = state.applyDomeDamage(35);
      expect(state.domeShield, equals(0));
      expect(state.domeHp, equals(80));
      expect(state.status, equals(RunStatus.active));

      state = state.applyDomeDamage(120);
      expect(state.domeHp, equals(0));
      expect(state.status, equals(RunStatus.defeat));
    });

    test('regenerates shield only after regen delay elapses', () {
      var state = RunState.initial(
        domeMaxShield: 50,
        shieldRegenPerSecond: 10,
        shieldRegenDelaySeconds: 3,
      ).applyDomeDamage(30);

      expect(state.domeShield, equals(20));

      state = state.tickShieldRegen(2.5);
      expect(state.domeShield, equals(20));

      // 1.5s more: first 0.5s finishes the 3s delay, remaining 1.0s heals 10.
      state = state.tickShieldRegen(1.5);
      expect(state.domeShield, closeTo(30, 1e-6));

      state = state.tickShieldRegen(5.0);
      expect(state.domeShield, equals(50));
    });

    test('records enemy kills and clears matching Force Focus ID', () {
      var state = RunState.initial()
          .setTargetPriority(TargetPriority.boss)
          .setForcedTarget('enemy_7');

      expect(state.targetPriority, equals(TargetPriority.boss));
      expect(state.forcedTargetEnemyId, equals('enemy_7'));

      state = state.recordEnemyKill(enemyId: 'enemy_3', xp: 5, scrap: 2);
      expect(state.enemiesDefeated, equals(1));
      expect(state.forcedTargetEnemyId, equals('enemy_7'));

      state = state.recordEnemyKill(enemyId: 'enemy_7', xp: 10, scrap: 5);
      expect(state.enemiesDefeated, equals(2));
      expect(state.xpEarned, equals(15));
      expect(state.scrapEarned, equals(7));
      expect(state.forcedTargetEnemyId, isNull);
    });
  });
}
