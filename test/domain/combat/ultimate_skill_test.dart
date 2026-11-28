import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/domain/combat/ultimate_skill.dart';

void main() {
  group('UltimateState & RunState Ultimates', () {
    test('Overdrive Pulse tracks active buff duration and full cooldown', () {
      var ult = const UltimateState.overdrivePulse();
      expect(ult.isReady, isTrue);
      expect(ult.isActive, isFalse);
      expect(ult.cooldownProgress, equals(1.0));

      ult = ult.trigger();
      expect(ult.isReady, isFalse);
      expect(ult.isActive, isTrue);
      expect(ult.activeRemainingSeconds, equals(5.0));
      expect(ult.remainingCooldownSeconds, equals(18.0));

      ult = ult.tick(3.0);
      expect(ult.isActive, isTrue);
      expect(ult.activeRemainingSeconds, closeTo(2.0, 1e-6));

      ult = ult.tick(3.0);
      expect(ult.isActive, isFalse);
      expect(ult.isReady, isFalse);

      ult = ult.tick(12.0);
      expect(ult.isReady, isTrue);
      expect(ult.cooldownProgress, equals(1.0));
    });

    test('Orbital EMP Repair restores shield and clears regen suppression', () {
      var state = RunState.initial(domeMaxShield: 50.0)
          .applyDomeDamage(40.0)
          .suppressShieldRegen(4.0);

      expect(state.domeShield, equals(10.0));
      expect(state.shieldRegenSuppressedSeconds, equals(4.0));

      state = state.triggerOrbitalUlt();
      expect(state.domeShield, equals(45.0));
      expect(state.shieldRegenSuppressedSeconds, equals(0.0));
      expect(state.orbitalUlt.isReady, isFalse);
    });
  });
}
