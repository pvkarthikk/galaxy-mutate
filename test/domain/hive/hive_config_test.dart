import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/hive/hive_config.dart';

void main() {
  group('HiveConfig', () {
    test('provides accurate Off, Mild, Standard, and Ruthless presets', () {
      const off = HiveConfig.off();
      expect(off.isEnabled, isFalse);
      expect(off.maxDamageMutations, equals(0));
      expect(off.behavioralMutationEnabled, isFalse);

      const mild = HiveConfig.mild();
      expect(mild.isEnabled, isTrue);
      expect(mild.triggerIntervalWaves, equals(5));
      expect(mild.resistancePercent, equals(0.25));
      expect(mild.weaknessBonusPercent, equals(0.35));
      expect(mild.maxDamageMutations, equals(1));
      expect(mild.behavioralMutationEnabled, isFalse);

      const standard = HiveConfig.standard();
      expect(standard.isEnabled, isTrue);
      expect(standard.triggerIntervalWaves, equals(3));
      expect(standard.resistancePercent, equals(0.40));
      expect(standard.weaknessBonusPercent, equals(0.35));
      expect(standard.maxDamageMutations, equals(2));
      expect(standard.behavioralMutationEnabled, isTrue);

      const ruthless = HiveConfig.ruthless();
      expect(ruthless.isEnabled, isTrue);
      expect(ruthless.triggerIntervalWaves, equals(2));
      expect(ruthless.resistancePercent, equals(0.55));
      expect(ruthless.weaknessBonusPercent, equals(0.30));
      expect(ruthless.maxDamageMutations, equals(2));
      expect(ruthless.behavioralMutationEnabled, isTrue);
    });

    test('clamps custom slider bounds and round-trips through JSON', () {
      final clamped = HiveConfig.custom(
        triggerIntervalWaves: 0,
        resistancePercent: 1.5,
        weaknessBonusPercent: -0.2,
        maxDamageMutations: 9,
        behavioralMutationEnabled: true,
      );

      expect(clamped.triggerIntervalWaves, equals(1));
      expect(clamped.resistancePercent, equals(0.75));
      expect(clamped.weaknessBonusPercent, equals(0.0));
      expect(clamped.maxDamageMutations, equals(2));

      final restored = HiveConfig.fromJson(clamped.toJson());
      expect(restored.preset, equals(HiveDifficultyPreset.custom));
      expect(restored.triggerIntervalWaves, equals(1));
      expect(restored.resistancePercent, equals(0.75));
      expect(restored.weaknessBonusPercent, equals(0.0));
      expect(restored.maxDamageMutations, equals(2));
      expect(restored.behavioralMutationEnabled, isTrue);
    });
  });
}
