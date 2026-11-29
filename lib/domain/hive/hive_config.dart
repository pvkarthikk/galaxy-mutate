/// Difficulty presets for the configurable 2-axis Hive evolution engine.
enum HiveDifficultyPreset { off, mild, standard, ruthless, custom }

/// User-configurable rules governing Damage and Behavioral Hive mutations.
class HiveConfig {
  const HiveConfig._({
    required this.preset,
    required this.triggerIntervalWaves,
    required this.resistancePercent,
    required this.weaknessBonusPercent,
    required this.maxDamageMutations,
    required this.behavioralMutationEnabled,
  });

  /// Disables both Damage and Behavioral Hive mutations.
  const HiveConfig.off()
    : this._(
        preset: HiveDifficultyPreset.off,
        triggerIntervalWaves: 10,
        resistancePercent: 0.0,
        weaknessBonusPercent: 0.0,
        maxDamageMutations: 0,
        behavioralMutationEnabled: false,
      );

  /// Gentle mutation cadence (1 active Damage Mutation, no Behavioral).
  const HiveConfig.mild()
    : this._(
        preset: HiveDifficultyPreset.mild,
        triggerIntervalWaves: 5,
        resistancePercent: 0.25,
        weaknessBonusPercent: 0.35,
        maxDamageMutations: 1,
        behavioralMutationEnabled: false,
      );

  /// Default balanced 2-axis evolution curve.
  const HiveConfig.standard()
    : this._(
        preset: HiveDifficultyPreset.standard,
        triggerIntervalWaves: 3,
        resistancePercent: 0.40,
        weaknessBonusPercent: 0.35,
        maxDamageMutations: 2,
        behavioralMutationEnabled: true,
      );

  /// High-pressure evolution cadence with 55% resistance.
  const HiveConfig.ruthless()
    : this._(
        preset: HiveDifficultyPreset.ruthless,
        triggerIntervalWaves: 2,
        resistancePercent: 0.55,
        weaknessBonusPercent: 0.30,
        maxDamageMutations: 2,
        behavioralMutationEnabled: true,
      );

  /// Custom slider configuration clamped to safe gameplay bounds.
  factory HiveConfig.custom({
    required int triggerIntervalWaves,
    required double resistancePercent,
    required double weaknessBonusPercent,
    required int maxDamageMutations,
    required bool behavioralMutationEnabled,
  }) {
    return HiveConfig._(
      preset: HiveDifficultyPreset.custom,
      triggerIntervalWaves: triggerIntervalWaves.clamp(1, 10),
      resistancePercent: resistancePercent.isFinite
          ? resistancePercent.clamp(0.0, 0.75)
          : 0.40,
      weaknessBonusPercent: weaknessBonusPercent.isFinite
          ? weaknessBonusPercent.clamp(0.0, 0.80)
          : 0.35,
      maxDamageMutations: maxDamageMutations.clamp(0, 2),
      behavioralMutationEnabled: behavioralMutationEnabled,
    );
  }

  /// Selected preset or [HiveDifficultyPreset.custom].
  final HiveDifficultyPreset preset;

  /// Number of waves between Axis-1 Damage Mutation triggers (`1..10`).
  final int triggerIntervalWaves;

  /// Damage reduction applied to resisted elements (`0.0..0.75`).
  final double resistancePercent;

  /// Bonus damage taken by the mutation's built-in weakness (`0.0..0.80`).
  final double weaknessBonusPercent;

  /// Maximum concurrent Damage Mutations enforced via FIFO replacement (`0..2`).
  final int maxDamageMutations;

  /// Whether Axis-2 Behavioral Mutations unlock at Wave 8+.
  final bool behavioralMutationEnabled;

  /// Whether any Hive evolution mechanic is enabled.
  bool get isEnabled =>
      preset != HiveDifficultyPreset.off &&
      (maxDamageMutations > 0 || behavioralMutationEnabled);

  /// Returns a clamped custom copy with updated fields.
  HiveConfig copyWith({
    int? triggerIntervalWaves,
    double? resistancePercent,
    double? weaknessBonusPercent,
    int? maxDamageMutations,
    bool? behavioralMutationEnabled,
  }) {
    return HiveConfig.custom(
      triggerIntervalWaves: triggerIntervalWaves ?? this.triggerIntervalWaves,
      resistancePercent: resistancePercent ?? this.resistancePercent,
      weaknessBonusPercent: weaknessBonusPercent ?? this.weaknessBonusPercent,
      maxDamageMutations: maxDamageMutations ?? this.maxDamageMutations,
      behavioralMutationEnabled:
          behavioralMutationEnabled ?? this.behavioralMutationEnabled,
    );
  }

  /// Serializes this [HiveConfig] into a JSON-compatible map.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'preset': preset.name,
      'triggerIntervalWaves': triggerIntervalWaves,
      'resistancePercent': resistancePercent,
      'weaknessBonusPercent': weaknessBonusPercent,
      'maxDamageMutations': maxDamageMutations,
      'behavioralMutationEnabled': behavioralMutationEnabled,
    };
  }

  /// Restores a [HiveConfig] from JSON, falling back cleanly on bad fields.
  factory HiveConfig.fromJson(Map<String, Object?> json) {
    final presetRaw = json['preset'];
    final presetName = presetRaw is String ? presetRaw : null;
    final preset = HiveDifficultyPreset.values.firstWhere(
      (p) => p.name == presetName,
      orElse: () => HiveDifficultyPreset.standard,
    );
    return switch (preset) {
      HiveDifficultyPreset.off => const HiveConfig.off(),
      HiveDifficultyPreset.mild => const HiveConfig.mild(),
      HiveDifficultyPreset.standard => const HiveConfig.standard(),
      HiveDifficultyPreset.ruthless => const HiveConfig.ruthless(),
      HiveDifficultyPreset.custom => HiveConfig.custom(
        triggerIntervalWaves: _safeInt(json['triggerIntervalWaves'], 3),
        resistancePercent: _safeDouble(json['resistancePercent'], 0.40),
        weaknessBonusPercent: _safeDouble(json['weaknessBonusPercent'], 0.35),
        maxDamageMutations: _safeInt(json['maxDamageMutations'], 2),
        behavioralMutationEnabled: json['behavioralMutationEnabled'] is bool
            ? json['behavioralMutationEnabled'] as bool
            : true,
      ),
    };
  }

  static int _safeInt(Object? raw, int fallback) {
    if (raw is int) {
      return raw;
    }
    if (raw is num && raw.isFinite) {
      return raw.toInt();
    }
    return fallback;
  }

  static double _safeDouble(Object? raw, double fallback) {
    if (raw is num) {
      final value = raw.toDouble();
      if (value.isFinite) {
        return value;
      }
    }
    return fallback;
  }
}
