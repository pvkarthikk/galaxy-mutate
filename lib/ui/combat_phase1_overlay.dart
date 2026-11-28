import 'package:material_ui/material_ui.dart';

import '../domain/combat/run_state.dart';
import '../engine/aegis_hive_game.dart';

/// Minimal Phase 1 HUD overlay displaying wave, dome vitals, and target mode.
class CombatPhase1Overlay extends StatelessWidget {
  /// Creates a [CombatPhase1Overlay] bound to [game].
  const CombatPhase1Overlay({super.key, required this.game});

  /// Hosted Flame game instance.
  final AegisHiveGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RunState>(
      valueListenable: game.runStateNotifier,
      builder: (context, state, _) {
        return Stack(
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12.0,
                  vertical: 8.0,
                ),
                child: Column(
                  children: [
                    _TopStatusBar(state: state),
                    const Spacer(),
                    _BottomControlBar(
                      state: state,
                      onCyclePriority: game.cycleTargetPriority,
                      onClearFocus: game.clearForceFocus,
                    ),
                  ],
                ),
              ),
            ),
            if (state.status != RunStatus.active)
              _EndRunModal(state: state, onRestart: game.restartRun),
          ],
        );
      },
    );
  }
}

class _TopStatusBar extends StatelessWidget {
  const _TopStatusBar({required this.state});

  final RunState state;

  @override
  Widget build(BuildContext context) {
    final bossBadge = _bossTagForWave(state.currentWave);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: const Color(0xCC0A1328),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0x5538BDF8)),
      ),
      child: Row(
        children: [
          Text(
            'WAVE ${state.currentWave} / ${state.totalWaves}',
            style: const TextStyle(
              color: Color(0xFFE6F1FF),
              fontSize: 13.0,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          if (bossBadge != null) ...[
            const SizedBox(width: 6.0),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 6.0,
                vertical: 2.0,
              ),
              decoration: BoxDecoration(
                color: const Color(0x33FBBF24),
                borderRadius: BorderRadius.circular(6.0),
                border: Border.all(color: const Color(0xAAFBBF24)),
              ),
              child: Text(
                bossBadge,
                style: const TextStyle(
                  color: Color(0xFFFBBF24),
                  fontSize: 10.0,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
          const Spacer(),
          _VitalBadge(
            label: 'SHD',
            value: state.domeShield.ceil(),
            color: const Color(0xFF38BDF8),
          ),
          const SizedBox(width: 10.0),
          _VitalBadge(
            label: 'HP',
            value: state.domeHp.ceil(),
            color: const Color(0xFF34D399),
          ),
          const SizedBox(width: 10.0),
          _VitalBadge(
            label: 'KILLS',
            value: state.enemiesDefeated,
            color: const Color(0xFFE6F1FF),
          ),
        ],
      ),
    );
  }

  static String? _bossTagForWave(int wave) {
    if (wave == 5 || wave == 10) {
      return 'MINI-BOSS';
    }
    if (wave == 15) {
      return 'BOSS';
    }
    return null;
  }
}

class _VitalBadge extends StatelessWidget {
  const _VitalBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: TextStyle(
            color: color.withValues(alpha: 0.78),
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          '$value',
          style: TextStyle(
            color: color,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _BottomControlBar extends StatelessWidget {
  const _BottomControlBar({
    required this.state,
    required this.onCyclePriority,
    required this.onClearFocus,
  });

  final RunState state;
  final VoidCallback onCyclePriority;
  final VoidCallback onClearFocus;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FilledButton.tonal(
          onPressed: onCyclePriority,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xDD0E1D3A),
            foregroundColor: const Color(0xFF9EE8FF),
            side: const BorderSide(color: Color(0x8838BDF8)),
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 10.0,
            ),
          ),
          child: Text(
            'TARGET: ${state.targetPriority.displayName.toUpperCase()}',
            style: const TextStyle(
              fontSize: 12.0,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ),
        if (state.forcedTargetEnemyId != null) ...[
          const SizedBox(width: 8.0),
          OutlinedButton(
            onPressed: onClearFocus,
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xDD2B210B),
              foregroundColor: const Color(0xFFFFD166),
              side: const BorderSide(color: Color(0xAAFFD166)),
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 10.0,
              ),
            ),
            child: const Text(
              'FOCUS',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _EndRunModal extends StatelessWidget {
  const _EndRunModal({required this.state, required this.onRestart});

  final RunState state;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final isVictory = state.status == RunStatus.victory;
    final accent = isVictory
        ? const Color(0xFF34D399)
        : const Color(0xFFFB7185);
    return ColoredBox(
      color: const Color(0xAA040712),
      child: Center(
        child: Container(
          width: 280.0,
          padding: const EdgeInsets.all(20.0),
          decoration: BoxDecoration(
            color: const Color(0xEE0B142A),
            borderRadius: BorderRadius.circular(16.0),
            border: Border.all(color: accent, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isVictory ? 'STAGE CLEARED' : 'DOME BREACHED',
                style: TextStyle(
                  color: accent,
                  fontSize: 20.0,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10.0),
              Text(
                'Wave ${state.currentWave}/${state.totalWaves} • ${state.enemiesDefeated} kills • ${state.scrapEarned} scrap',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFCBD5E1),
                  fontSize: 13.0,
                ),
              ),
              const SizedBox(height: 16.0),
              FilledButton(
                onPressed: onRestart,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: const Color(0xFF050814),
                ),
                child: const Text(
                  'PLAY AGAIN',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
