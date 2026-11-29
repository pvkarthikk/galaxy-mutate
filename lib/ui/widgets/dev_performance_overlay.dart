import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../engine/aegis_hive_game.dart';
import '../../engine/debug/performance_monitor.dart';

/// Development-only top-right diagnostic HUD showing frame timings, pool reuse,
/// synergy chains, and Hive adaptation effectiveness.
///
/// Strictly compiled/shown only when [kDebugMode] is `true`.
class DevPerformanceOverlay extends StatelessWidget {
  /// Creates a [DevPerformanceOverlay] bound to [game].
  const DevPerformanceOverlay({super.key, required this.game});

  /// Owning Flame combat game instance.
  final AegisHiveGame game;

  @override
  Widget build(BuildContext context) {
    final notifier = game.performanceMonitor.notifier;
    if (!kDebugMode || !game.performanceMonitor.isEnabled || notifier == null) {
      return const SizedBox.shrink();
    }

    return ValueListenableBuilder<bool>(
      valueListenable: game.showDevPerfOverlay,
      builder: (context, visible, _) {
        if (!visible) {
          return const SizedBox.shrink();
        }
        return IgnorePointer(
          child: ValueListenableBuilder<PerformanceSnapshot>(
            valueListenable: notifier,
            builder: (context, snap, _) {
              final recent = snap.recentChains.length <= 3
                  ? snap.recentChains
                  : snap.recentChains.sublist(snap.recentChains.length - 3);
              return Container(
                key: const Key('dev_performance_overlay'),
                constraints: const BoxConstraints(maxWidth: 198.0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8.0,
                  vertical: 6.0,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xD8050B18),
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(
                    color: const Color(0x8838BDF8),
                    width: 1.0,
                  ),
                ),
                child: DefaultTextStyle(
                  style: const TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontFamily: 'monospace',
                    fontSize: 9.0,
                    height: 1.28,
                    fontWeight: FontWeight.w600,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FPS ${snap.fps.toStringAsFixed(0)}  '
                        'MS ${snap.avgFrameTimeMs.toStringAsFixed(1)} '
                        '(pk ${snap.peakFrameTimeMs.toStringAsFixed(1)})',
                        style: const TextStyle(
                          color: Color(0xFF38BDF8),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'E:${snap.activeEnemies} P:${snap.activeProjectiles} '
                        'Fx:${snap.activeParticles + snap.activeCallouts}',
                      ),
                      Text(
                        'Pool P:${(snap.projectilePoolHitRate * 100).round()}% '
                        'Fx:${(snap.particlePoolHitRate * 100).round()}%',
                      ),
                      Text(
                        'Hits/s ${snap.hitsPerSecond.toStringAsFixed(1)}  '
                        'Syn/s ${snap.synergiesPerSecond.toStringAsFixed(1)}',
                      ),
                      if (snap.mutationSummary.isNotEmpty)
                        Text(
                          snap.mutationSummary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFFFCA5A5)),
                        ),
                      if (recent.isNotEmpty)
                        Text(
                          'Chain: ${recent.join(' -> ')}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFFFDE68A)),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
