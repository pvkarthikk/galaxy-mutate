import 'package:material_ui/material_ui.dart';

import '../data/session_controller.dart';
import '../domain/combat/wave_spec.dart';
import '../domain/hive/hive_config.dart';
import '../engine/aegis_hive_game.dart';

/// Screen 2: Configurable 2-axis Hive Evolution presets & custom slider tuning.
class HiveConfigScreen extends StatelessWidget {
  /// Creates a [HiveConfigScreen] bound to [sessionController].
  const HiveConfigScreen({super.key, required this.sessionController});

  /// Active session controller holding persistent or sandbox [HiveConfig].
  final SessionController sessionController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: sessionController,
      builder: (context, _) {
        final cfg = sessionController.profile.hiveConfig;
        final swarm = sessionController.profile.swarmConfig;
        final selectedStage = sessionController.profile.selectedStage;
        final estTotal = StageWaveCatalog.estimateTotalEnemies(
          stageNumber: selectedStage,
          swarmConfig: swarm,
        );
        final isGodMode = sessionController.isGodMode;
        return Scaffold(
          backgroundColor: AegisHiveGame.spaceBackgroundColor,
          appBar: AppBar(
            backgroundColor: const Color(0xFF0A1328),
            foregroundColor: const Color(0xFFE6F1FF),
            title: Row(
              children: [
                const Text(
                  'HIVE CONFIG',
                  style: TextStyle(
                    fontSize: 16.0,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
                if (isGodMode) ...[
                  const SizedBox(width: 8.0),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6.0,
                      vertical: 2.0,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x33FFD166),
                      borderRadius: BorderRadius.circular(6.0),
                      border: Border.all(color: const Color(0xCCFFD166)),
                    ),
                    child: const Text(
                      '[LAB*]',
                      style: TextStyle(
                        color: Color(0xFFFFD166),
                        fontSize: 10.0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(14.0),
              children: [
                _SectionCard(
                  title: 'EVOLUTION PRESETS',
                  subtitle:
                      'Tune how aggressively the Hive adapts to your build.',
                  child: Wrap(
                    spacing: 8.0,
                    runSpacing: 8.0,
                    children: [
                      _PresetButton(
                        buttonKey: const Key('hive_preset_off'),
                        label: 'OFF',
                        detail: 'No mutations',
                        selected: cfg.preset == HiveDifficultyPreset.off,
                        accent: const Color(0xFF64748B),
                        onTap: () => sessionController.updateHiveConfig(
                          const HiveConfig.off(),
                        ),
                      ),
                      _PresetButton(
                        buttonKey: const Key('hive_preset_mild'),
                        label: 'MILD',
                        detail: 'Every 5W • 25% res',
                        selected: cfg.preset == HiveDifficultyPreset.mild,
                        accent: const Color(0xFF34D399),
                        onTap: () => sessionController.updateHiveConfig(
                          const HiveConfig.mild(),
                        ),
                      ),
                      _PresetButton(
                        buttonKey: const Key('hive_preset_standard'),
                        label: 'STANDARD',
                        detail: 'Every 3W • 40% res',
                        selected: cfg.preset == HiveDifficultyPreset.standard,
                        accent: const Color(0xFF38BDF8),
                        onTap: () => sessionController.updateHiveConfig(
                          const HiveConfig.standard(),
                        ),
                      ),
                      _PresetButton(
                        buttonKey: const Key('hive_preset_ruthless'),
                        label: 'RUTHLESS',
                        detail: 'Every 2W • 55% res',
                        selected: cfg.preset == HiveDifficultyPreset.ruthless,
                        accent: const Color(0xFFFB7185),
                        onTap: () => sessionController.updateHiveConfig(
                          const HiveConfig.ruthless(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12.0),
                _SectionCard(
                  title: cfg.preset == HiveDifficultyPreset.custom
                      ? 'CUSTOM TUNING (ACTIVE)'
                      : 'CUSTOM SLIDERS',
                  subtitle:
                      'Adjusting any slider switches to a custom rule profile.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SliderRow(
                        sliderKey: const Key('hive_slider_interval'),
                        label: 'Mutation Interval',
                        valueLabel: 'Every ${cfg.triggerIntervalWaves} waves',
                        value: cfg.triggerIntervalWaves.toDouble(),
                        min: 1.0,
                        max: 10.0,
                        divisions: 9,
                        accent: const Color(0xFF38BDF8),
                        onChanged: (val) => sessionController.updateHiveConfig(
                          cfg.copyWith(triggerIntervalWaves: val.round()),
                        ),
                      ),
                      const Divider(color: Color(0xFF1E293B)),
                      _SliderRow(
                        sliderKey: const Key('hive_slider_resistance'),
                        label: 'Element Resistance',
                        valueLabel: '${(cfg.resistancePercent * 100).round()}%',
                        value: cfg.resistancePercent,
                        min: 0.0,
                        max: 0.75,
                        divisions: 15,
                        accent: const Color(0xFFFB7185),
                        onChanged: (val) => sessionController.updateHiveConfig(
                          cfg.copyWith(resistancePercent: val),
                        ),
                      ),
                      const Divider(color: Color(0xFF1E293B)),
                      _SliderRow(
                        sliderKey: const Key('hive_slider_weakness'),
                        label: 'Built-In Weakness Bonus',
                        valueLabel:
                            '+${(cfg.weaknessBonusPercent * 100).round()}%',
                        value: cfg.weaknessBonusPercent,
                        min: 0.0,
                        max: 0.80,
                        divisions: 16,
                        accent: const Color(0xFF34D399),
                        onChanged: (val) => sessionController.updateHiveConfig(
                          cfg.copyWith(weaknessBonusPercent: val),
                        ),
                      ),
                      const Divider(color: Color(0xFF1E293B)),
                      _SliderRow(
                        sliderKey: const Key('hive_slider_max_mutations'),
                        label: 'Max Damage Mutations (FIFO)',
                        valueLabel: '${cfg.maxDamageMutations}',
                        value: cfg.maxDamageMutations.toDouble(),
                        min: 0.0,
                        max: 2.0,
                        divisions: 2,
                        accent: const Color(0xFFFFD166),
                        onChanged: (val) => sessionController.updateHiveConfig(
                          cfg.copyWith(maxDamageMutations: val.round()),
                        ),
                      ),
                      const Divider(color: Color(0xFF1E293B)),
                      SwitchListTile.adaptive(
                        key: const Key('hive_switch_behavioral'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Behavioral Mutations (Wave 8+)',
                          style: TextStyle(
                            color: Color(0xFFE6F1FF),
                            fontSize: 13.0,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          'Enables Void Blinkers, EMP Disruptors, Cloaked Stalkers & Acid Spitters.',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11.0,
                          ),
                        ),
                        value: cfg.behavioralMutationEnabled,
                        activeThumbColor: const Color(0xFFE879F9),
                        onChanged: (enabled) =>
                            sessionController.updateHiveConfig(
                              cfg.copyWith(behavioralMutationEnabled: enabled),
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12.0),
                _SectionCard(
                  title: 'SWARM & WAVE CONTROL',
                  subtitle:
                      'Control enemy swarm density, simultaneous battlefield cap & wave cadence. Stage $selectedStage est.: ~$estTotal foes.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8.0,
                        runSpacing: 8.0,
                        children: [
                          _PresetButton(
                            buttonKey: const Key('swarm_preset_light'),
                            label: 'LIGHT',
                            detail: '0.5x foes • Cap 30',
                            selected: swarm == const SwarmWaveConfig.light(),
                            accent: const Color(0xFF34D399),
                            onTap: () => sessionController.updateSwarmConfig(
                              const SwarmWaveConfig.light(),
                            ),
                          ),
                          _PresetButton(
                            buttonKey: const Key('swarm_preset_standard'),
                            label: 'STANDARD',
                            detail: '1.0x foes • Cap 60',
                            selected: swarm == const SwarmWaveConfig.standard(),
                            accent: const Color(0xFF38BDF8),
                            onTap: () => sessionController.updateSwarmConfig(
                              const SwarmWaveConfig.standard(),
                            ),
                          ),
                          _PresetButton(
                            buttonKey: const Key('swarm_preset_heavy'),
                            label: 'HEAVY',
                            detail: '1.5x foes • Cap 80',
                            selected: swarm == const SwarmWaveConfig.heavy(),
                            accent: const Color(0xFFFFD166),
                            onTap: () => sessionController.updateSwarmConfig(
                              const SwarmWaveConfig.heavy(),
                            ),
                          ),
                          _PresetButton(
                            buttonKey: const Key('swarm_preset_chaos'),
                            label: 'CHAOS',
                            detail: '2.5x foes • Cap 120',
                            selected: swarm == const SwarmWaveConfig.chaos(),
                            accent: const Color(0xFFFB7185),
                            onTap: () => sessionController.updateSwarmConfig(
                              const SwarmWaveConfig.chaos(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10.0),
                      _SliderRow(
                        sliderKey: const Key('hive_slider_swarm_density'),
                        label: 'Swarm Size Multiplier',
                        valueLabel:
                            '${swarm.swarmDensityMultiplier.toStringAsFixed(1)}x',
                        value: swarm.swarmDensityMultiplier,
                        min: 0.5,
                        max: 3.0,
                        divisions: 5,
                        accent: const Color(0xFF38BDF8),
                        onChanged: (val) => sessionController.updateSwarmConfig(
                          swarm.copyWith(swarmDensityMultiplier: val),
                        ),
                      ),
                      const Divider(color: Color(0xFF1E293B)),
                      _SliderRow(
                        sliderKey: const Key('hive_slider_max_enemies'),
                        label: 'Max Active Enemies',
                        valueLabel: '${swarm.maxSimultaneousEnemies}',
                        value: swarm.maxSimultaneousEnemies.toDouble(),
                        min: 10.0,
                        max: 120.0,
                        divisions: 11,
                        accent: const Color(0xFFFFD166),
                        onChanged: (val) => sessionController.updateSwarmConfig(
                          swarm.copyWith(maxSimultaneousEnemies: val.round()),
                        ),
                      ),
                      const Divider(color: Color(0xFF1E293B)),
                      _SliderRow(
                        sliderKey: const Key('hive_slider_spawn_pace'),
                        label: 'Wave Spawn Pace',
                        valueLabel:
                            '${swarm.spawnPaceMultiplier.toStringAsFixed(2)}x',
                        value: swarm.spawnPaceMultiplier,
                        min: 0.5,
                        max: 2.0,
                        divisions: 6,
                        accent: const Color(0xFFE879F9),
                        onChanged: (val) => sessionController.updateSwarmConfig(
                          swarm.copyWith(spawnPaceMultiplier: val),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xEE0A1328),
      borderRadius: BorderRadius.circular(14.0),
      child: Container(
        padding: const EdgeInsets.all(14.0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14.0),
          border: Border.all(color: const Color(0x4438BDF8)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Color(0xFF9EE8FF),
                fontSize: 12.0,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 4.0),
            Text(
              subtitle,
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
            ),
            const SizedBox(height: 12.0),
            child,
          ],
        ),
      ),
    );
  }
}

class _PresetButton extends StatelessWidget {
  const _PresetButton({
    required this.buttonKey,
    required this.label,
    required this.detail,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final String detail;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: buttonKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10.0),
      child: Container(
        width: 185.0,
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.18)
              : const Color(0xFF0E1B36),
          borderRadius: BorderRadius.circular(10.0),
          border: Border.all(
            color: selected ? accent : const Color(0x44334155),
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? accent : const Color(0xFFE6F1FF),
                fontSize: 13.0,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2.0),
            Text(
              detail,
              style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.0),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.sliderKey,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.accent,
    required this.onChanged,
  });

  final Key sliderKey;
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final Color accent;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFE6F1FF),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              valueLabel,
              style: TextStyle(
                color: accent,
                fontSize: 12.0,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        Slider(
          key: sliderKey,
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          activeColor: accent,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
