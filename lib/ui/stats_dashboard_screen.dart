import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/progression/combo_codex.dart';
import '../domain/progression/offline_stats.dart';
import '../domain/progression/player_profile.dart';
import '../domain/weapons/weapon_catalog.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';
import 'widgets/element_badge.dart';
import 'widgets/weapon_glyph.dart';

/// Screen displaying lifetime offline gameplay telemetry, arsenal usage, and
/// recent run history stored cleanly on device.
class StatsDashboardScreen extends StatelessWidget {
  /// Creates a [StatsDashboardScreen] reading analytics from [profile].
  const StatsDashboardScreen({super.key, required this.profile});

  /// Player profile whose offline analytics are rendered.
  final PlayerProfile profile;

  @override
  Widget build(BuildContext context) {
    final stats = profile.analytics;
    final winRatePct = profile.totalRunsPlayed == 0
        ? 0
        : ((profile.totalVictories / profile.totalRunsPlayed) * 100).round();

    final sortedWeapons =
        stats.weaponRunCounts.entries.where((entry) => entry.value > 0).toList()
          ..sort((a, b) {
            final cmp = b.value.compareTo(a.value);
            return cmp != 0 ? cmp : a.key.index.compareTo(b.key.index);
          });
    final maxWeaponRuns = sortedWeapons.isEmpty ? 1 : sortedWeapons.first.value;

    return Scaffold(
      backgroundColor: AegisHiveGame.spaceBackgroundColor,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1328),
        foregroundColor: const Color(0xFF9EE8FF),
        title: const Text(
          'COMMAND STATS & HISTORY',
          style: TextStyle(
            fontSize: 15.0,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.8,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          key: const Key('stats_dashboard_list'),
          padding: const EdgeInsets.all(14.0),
          children: [
            _SectionCard(
              title: 'LIFETIME TELEMETRY',
              borderColor: const Color(0x5538BDF8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tileWidth = constraints.maxWidth >= 420
                      ? (constraints.maxWidth - 24.0) / 4
                      : (constraints.maxWidth - 8.0) / 2;
                  return Wrap(
                    spacing: 8.0,
                    runSpacing: 8.0,
                    children: [
                      _KpiTile(
                        width: tileWidth,
                        label: 'RUNS',
                        value: '${profile.totalRunsPlayed}',
                        accent: const Color(0xFF38BDF8),
                      ),
                      _KpiTile(
                        width: tileWidth,
                        label: 'WIN RATE',
                        value: '$winRatePct%',
                        accent: const Color(0xFF34D399),
                      ),
                      _KpiTile(
                        width: tileWidth,
                        label: 'KILLS',
                        value: '${stats.totalEnemiesDefeated}',
                        accent: const Color(0xFFFB7185),
                      ),
                      _KpiTile(
                        width: tileWidth,
                        label: 'COMBAT TIME',
                        value: _formatTotalDuration(stats.totalCombatSeconds),
                        accent: const Color(0xFF9EE8FF),
                      ),
                      _KpiTile(
                        width: tileWidth,
                        label: 'REACTIONS',
                        value: '${stats.totalReactionsTriggered}',
                        accent: const Color(0xFFFF7B54),
                      ),
                      _KpiTile(
                        width: tileWidth,
                        label: 'FUSIONS',
                        value: '${stats.totalFusionsActivated}',
                        accent: const Color(0xFFFFD166),
                      ),
                      _KpiTile(
                        width: tileWidth,
                        label: 'DAILIES',
                        value: '${stats.completedDailyDates.length}',
                        accent: const Color(0xFFA78BFA),
                      ),
                      _KpiTile(
                        width: tileWidth,
                        label: 'CODEX',
                        value:
                            '${profile.discoveredFusions.length}/${ComboCodexView.totalPairs}',
                        accent: const Color(0xFFFDE68A),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12.0),
            _SectionCard(
              title: 'HIVE ADAPTATION COUNTERPLAY',
              borderColor: const Color(0x55FB7185),
              child: Wrap(
                spacing: 10.0,
                runSpacing: 8.0,
                children: [
                  _CounterPill(
                    label: 'MITIGATED BY ARMOR',
                    value: '${stats.totalDamageMitigated.round()}',
                    color: const Color(0xFFFCA5A5),
                  ),
                  _CounterPill(
                    label: 'WEAKNESS BONUS DEALT',
                    value: '+${stats.totalWeaknessBonusDamage.round()}',
                    color: const Color(0xFF34D399),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12.0),
            _SectionCard(
              title: 'TOP WEAPON USAGE',
              borderColor: const Color(0x55FFD166),
              child: sortedWeapons.isEmpty
                  ? const Text(
                      'Complete a run with mounted turrets to track arsenal usage.',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 12.0,
                      ),
                    )
                  : Column(
                      children: [
                        for (final entry in sortedWeapons) ...[
                          _WeaponUsageRow(
                            weaponId: entry.key,
                            runs: entry.value,
                            ratio: (entry.value / maxWeaponRuns).clamp(
                              0.0,
                              1.0,
                            ),
                          ),
                          if (entry != sortedWeapons.last)
                            const SizedBox(height: 8.0),
                        ],
                      ],
                    ),
            ),
            const SizedBox(height: 12.0),
            _SectionCard(
              title: 'RECENT RUN HISTORY (LAST 10)',
              borderColor: const Color(0x5594A3B8),
              child: stats.recentRuns.isEmpty
                  ? const Text(
                      'No runs recorded yet. Deploy from the Command Hub to begin.',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 12.0,
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < stats.recentRuns.length; i++) ...[
                          _RunHistoryTile(entry: stats.recentRuns[i]),
                          if (i < stats.recentRuns.length - 1)
                            const SizedBox(height: 8.0),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.borderColor,
    required this.child,
  });

  final String title;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF9EE8FF),
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 10.0),
          child,
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.width,
    required this.label,
    required this.value,
    required this.accent,
  });

  final double width;
  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
        decoration: BoxDecoration(
          color: const Color(0xFF0E1B36),
          borderRadius: BorderRadius.circular(9.0),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2.0),
            Text(
              value,
              style: TextStyle(
                color: accent,
                fontSize: 16.0,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CounterPill extends StatelessWidget {
  const _CounterPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1B36),
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              '$label: ',
              style: const TextStyle(
                color: Color(0xFFCBD5E1),
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 12.0,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeaponUsageRow extends StatelessWidget {
  const _WeaponUsageRow({
    required this.weaponId,
    required this.runs,
    required this.ratio,
  });

  final WeaponId weaponId;
  final int runs;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final def = WeaponCatalog.definitionFor(weaponId);
    final accent = AegisHiveGame.colorForElement(def.element);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6.0,
          runSpacing: 4.0,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WeaponGlyph(weaponId: weaponId, accentColor: accent, size: 22.0),
            Text(
              def.displayName,
              style: const TextStyle(
                color: Color(0xFFE6F1FF),
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            ElementBadge(element: def.element, compact: true),
            Text(
              '$runs ${runs == 1 ? 'run' : 'runs'}',
              style: const TextStyle(
                color: Color(0xFFCBD5E1),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4.0),
        ClipRRect(
          borderRadius: BorderRadius.circular(4.0),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 5.0,
            backgroundColor: const Color(0xFF1E293B),
            valueColor: AlwaysStoppedAnimation<Color>(accent),
          ),
        ),
      ],
    );
  }
}

class _RunHistoryTile extends StatelessWidget {
  const _RunHistoryTile({required this.entry});

  final RunHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final accent = entry.isVictory
        ? const Color(0xFF34D399)
        : const Color(0xFFFB7185);
    return Container(
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1B36),
        borderRadius: BorderRadius.circular(9.0),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Wrap(
        spacing: 8.0,
        runSpacing: 4.0,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(5.0),
            ),
            child: Text(
              entry.isVictory ? 'VICTORY' : 'DEFEAT',
              style: TextStyle(
                color: accent,
                fontSize: 10.0,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          if (entry.dailyChallengeDateKey != null)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 6.0,
                vertical: 2.0,
              ),
              decoration: BoxDecoration(
                color: const Color(0x33A78BFA),
                borderRadius: BorderRadius.circular(5.0),
              ),
              child: Text(
                'DAILY ${entry.dailyChallengeDateKey}',
                style: const TextStyle(
                  color: Color(0xFFD8B4FE),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          Text(
            'S-${entry.stageNumber.toString().padLeft(2, '0')} • W${entry.waveReached}/15',
            style: const TextStyle(
              color: Color(0xFFE6F1FF),
              fontSize: 12.0,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${entry.enemiesDefeated} kills • '
            '${_formatTotalDuration(entry.runDurationSeconds)} • '
            'Rx:${entry.reactionTriggers} • '
            'Fus:${entry.fusionActivations} • '
            '+${entry.scrapEarned} Scrap',
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.0),
          ),
        ],
      ),
    );
  }
}

String _formatTotalDuration(double seconds) {
  final total = math.max(0, seconds.round());
  final hours = total ~/ 3600;
  final mins = (total % 3600) ~/ 60;
  final secs = total % 60;
  if (hours > 0) {
    return '${hours}h ${mins}m';
  }
  return '${mins}m ${secs.toString().padLeft(2, '0')}s';
}
