import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/session_controller.dart';
import '../domain/combat/element_type.dart';
import '../domain/hive/mutations.dart';
import '../domain/progression/next_goal_tracker.dart';
import '../domain/progression/run_outcome.dart';
import '../domain/progression/stage_catalog.dart';
import '../domain/synergy/fusion_matrix.dart';
import '../engine/aegis_hive_game.dart';
import 'widgets/element_badge.dart';

/// Screen 5: Post-Run Debrief with Damage & Mutation Breakdown and 1-tap retry.
class PostRunDebriefScreen extends StatelessWidget {
  /// Creates a [PostRunDebriefScreen].
  const PostRunDebriefScreen({
    super.key,
    required this.sessionController,
    required this.outcome,
    required this.isGodMode,
    required this.onRetryStage,
    required this.onReturnToHub,
    this.onNextStage,
  });

  /// Active session controller holding current Scrap/Blueprints for 1-tap upgrades.
  final SessionController sessionController;

  /// Summary of the finished combat run.
  final RunOutcomeSummary outcome;

  /// Whether this run occurred inside ephemeral God Mode.
  final bool isGodMode;

  /// Launches a fresh attempt on the same stage.
  final VoidCallback onRetryStage;

  /// Optional callback advancing to `outcome.stageNumber + 1` on victory.
  final VoidCallback? onNextStage;

  /// Returns to the Command Hub screen.
  final VoidCallback onReturnToHub;

  @override
  Widget build(BuildContext context) {
    final stage = StageCatalog.stageFor(outcome.stageNumber);
    final accent = outcome.isVictory
        ? const Color(0xFF34D399)
        : const Color(0xFFFB7185);

    return Scaffold(
      backgroundColor: AegisHiveGame.spaceBackgroundColor,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: sessionController,
          builder: (context, _) {
            final profile = sessionController.profile;
            final quickPurchase = NextGoalTracker.findBestAffordablePurchase(
              profile,
            );
            final nextGoal = NextGoalTracker.computeNextGoal(profile);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14.0, 14.0, 14.0, 8.0),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14.0),
                        decoration: BoxDecoration(
                          color: const Color(0xEE0A1328),
                          borderRadius: BorderRadius.circular(14.0),
                          border: Border.all(color: accent, width: 1.5),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7.0,
                                    vertical: 3.0,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(6.0),
                                  ),
                                  child: Text(
                                    stage.sectorTag,
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 11.0,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8.0),
                                Expanded(
                                  child: Text(
                                    outcome.isVictory
                                        ? 'STAGE CLEARED'
                                        : 'DOME BREACHED',
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 18.0,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ),
                                if (isGodMode)
                                  const _PillBadge(
                                    label: '[LAB*]',
                                    color: Color(0xFFFFD166),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6.0),
                            Text(
                              '${stage.name} • Wave ${outcome.waveReached}/15 • ${outcome.enemiesDefeated} kills',
                              style: const TextStyle(
                                color: Color(0xFFCBD5E1),
                                fontSize: 12.5,
                              ),
                            ),
                            if (isGodMode) ...[
                              const SizedBox(height: 4.0),
                              const Text(
                                'Session-only — rewards not saved to disk',
                                style: TextStyle(
                                  color: Color(0xFFFFD166),
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10.0),
                      _RewardsSummaryCard(outcome: outcome),
                      if (nextGoal != null) ...[
                        const SizedBox(height: 10.0),
                        _NextGoalProgressCard(goal: nextGoal),
                      ],
                      const SizedBox(height: 10.0),
                      _DamageAndMutationBreakdownCard(outcome: outcome),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(14.0, 8.0, 14.0, 10.0),
                  decoration: const BoxDecoration(
                    color: Color(0xFF060C1D),
                    border: Border(
                      top: BorderSide(color: Color(0x4438BDF8), width: 1.0),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (quickPurchase != null) ...[
                        FilledButton.icon(
                          key: const Key('debrief_upgrade_and_retry'),
                          onPressed: () async {
                            await _applyQuickPurchase(quickPurchase);
                            if (!context.mounted) {
                              return;
                            }
                            onRetryStage();
                          },
                          icon: Icon(
                            quickPurchase.kind == NextGoalKind.weaponUnlock
                                ? Icons.auto_awesome_rounded
                                : Icons.bolt_rounded,
                          ),
                          label: Text(
                            _quickPurchaseLabel(quickPurchase),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFFD166),
                            foregroundColor: const Color(0xFF050814),
                            padding: const EdgeInsets.symmetric(
                              vertical: 10.0,
                              horizontal: 12.0,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6.0),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              key: const Key('debrief_retry'),
                              onPressed: onRetryStage,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF38BDF8),
                                foregroundColor: const Color(0xFF050814),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10.0,
                                ),
                              ),
                              child: const Text(
                                'RETRY STAGE',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                          if (onNextStage != null) ...[
                            const SizedBox(width: 8.0),
                            Expanded(
                              child: FilledButton(
                                key: const Key('debrief_next_stage'),
                                onPressed: onNextStage,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF34D399),
                                  foregroundColor: const Color(0xFF050814),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10.0,
                                  ),
                                ),
                                child: const Text(
                                  'NEXT STAGE',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6.0),
                      OutlinedButton(
                        key: const Key('debrief_hub'),
                        onPressed: onReturnToHub,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF9EE8FF),
                          side: const BorderSide(color: Color(0x6638BDF8)),
                          padding: const EdgeInsets.symmetric(vertical: 10.0),
                        ),
                        child: const Text(
                          'COMMAND HUB',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _applyQuickPurchase(NextGoalSummary purchase) async {
    switch (purchase.kind) {
      case NextGoalKind.weaponUnlock:
        if (purchase.weaponId != null) {
          await sessionController.unlockWeapon(purchase.weaponId!);
        }
      case NextGoalKind.chipUnlock:
        if (purchase.chipId != null) {
          await sessionController.unlockChip(purchase.chipId!);
          if (sessionController.profile.unlockedChips.contains(
                purchase.chipId!,
              ) &&
              !sessionController.profile.equippedChips.contains(
                purchase.chipId!,
              )) {
            await sessionController.toggleEquipChip(purchase.chipId!);
          }
        }
      case NextGoalKind.upgradeMilestone:
      case NextGoalKind.upgradeLevel:
        if (purchase.upgradeId != null) {
          await sessionController.purchaseUpgrade(purchase.upgradeId!);
        }
      case NextGoalKind.codexMilestone:
        break;
    }
  }

  String _quickPurchaseLabel(NextGoalSummary purchase) {
    return switch (purchase.kind) {
      NextGoalKind.weaponUnlock =>
        'UNLOCK ${purchase.title.toUpperCase()} (${purchase.targetValue} ${purchase.unitLabel}) & RETRY',
      NextGoalKind.chipUnlock =>
        'UNLOCK & EQUIP ${purchase.title.toUpperCase()} (${purchase.targetValue} ${purchase.unitLabel}) & RETRY',
      NextGoalKind.upgradeMilestone || NextGoalKind.upgradeLevel =>
        'BUY ${purchase.title.toUpperCase()} (${purchase.targetValue} ${purchase.unitLabel}) & RETRY',
      NextGoalKind.codexMilestone => 'RETRY STAGE',
    };
  }
}

class _NextGoalProgressCard extends StatelessWidget {
  const _NextGoalProgressCard({required this.goal});

  final NextGoalSummary goal;

  @override
  Widget build(BuildContext context) {
    final accent = goal.isReady
        ? const Color(0xFFFFD166)
        : const Color(0xFF38BDF8);
    return Container(
      key: const Key('debrief_next_goal_card'),
      padding: const EdgeInsets.all(11.0),
      decoration: BoxDecoration(
        color: goal.isReady ? const Color(0xEE1E1809) : const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: accent.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                goal.isReady ? Icons.auto_awesome_rounded : Icons.flag_rounded,
                size: 14.0,
                color: accent,
              ),
              const SizedBox(width: 6.0),
              Expanded(
                child: Text(
                  goal.isReady
                      ? 'UNLOCK READY: ${goal.title.toUpperCase()}'
                      : 'NEXT GOAL: ${goal.title.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: accent,
                    fontSize: 11.0,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 6.0),
              Text(
                '${math.min(goal.currentValue, goal.targetValue)}/${goal.targetValue} ${goal.unitLabel}',
                style: const TextStyle(
                  color: Color(0xFFE6F1FF),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6.0),
          ClipRRect(
            borderRadius: BorderRadius.circular(4.0),
            child: LinearProgressIndicator(
              value: goal.progress,
              minHeight: 5.5,
              backgroundColor: const Color(0xFF1E293B),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          const SizedBox(height: 5.0),
          Text(
            goal.subtitle,
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 11.0,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RewardsSummaryCard extends StatelessWidget {
  const _RewardsSummaryCard({required this.outcome});

  final RunOutcomeSummary outcome;

  @override
  Widget build(BuildContext context) {
    final newCount = outcome.newlyDiscoveredFusions.length;
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0x4438BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _RewardTile(
                  label: 'SCRAP EARNED',
                  value: '+${outcome.totalScrapAwarded}',
                  sublabel: outcome.isVictory
                      ? 'Includes +${outcome.clearBonusScrap} clear'
                      : '100% retained on defeat',
                  accent: const Color(0xFFFFD166),
                ),
              ),
              const SizedBox(width: 8.0),
              Expanded(
                child: _RewardTile(
                  label: 'BLUEPRINTS',
                  value: '+${outcome.totalBlueprintsAwarded}',
                  sublabel: outcome.isVictory
                      ? 'Boss + clear rewards'
                      : 'Boss drops kept',
                  accent: const Color(0xFF38BDF8),
                ),
              ),
            ],
          ),
          if (newCount > 0) ...[
            const SizedBox(height: 8.0),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10.0,
                vertical: 6.0,
              ),
              decoration: BoxDecoration(
                color: const Color(0x22FFD166),
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(color: const Color(0x88FFD166)),
              ),
              child: Text(
                'NEW CODEX COMBOS ($newCount): ${outcome.newlyDiscoveredFusions.map((k) => FusionCatalog.pairFor(k.first, k.second).pairName).join(', ')}',
                style: const TextStyle(
                  color: Color(0xFFFFE58F),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RewardTile extends StatelessWidget {
  const _RewardTile({
    required this.label,
    required this.value,
    required this.sublabel,
    required this.accent,
  });

  final String label;
  final String value;
  final String sublabel;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1B36),
        borderRadius: BorderRadius.circular(10.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 10.0,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2.0),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 20.0,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            sublabel,
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _DamageAndMutationBreakdownCard extends StatelessWidget {
  const _DamageAndMutationBreakdownCard({required this.outcome});

  final RunOutcomeSummary outcome;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('debrief_damage_chart'),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0x44FB7185)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'DAMAGE & MUTATION BREAKDOWN',
            style: TextStyle(
              color: Color(0xFFFDA4AF),
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8.0),
          Wrap(
            key: const Key('debrief_run_stats'),
            spacing: 6.0,
            runSpacing: 6.0,
            children: [
              _StatBadge(
                label: 'DURATION',
                value: _formatDuration(outcome.runDurationSeconds),
              ),
              _StatBadge(
                label: 'REACTIONS',
                value: '${outcome.reactionTriggers}',
              ),
              _StatBadge(
                label: 'FUSIONS',
                value: '${outcome.fusionActivations}',
              ),
              if (outcome.damageMitigatedByMutations > 0 ||
                  outcome.weaknessBonusDamage > 0) ...[
                _StatBadge(
                  label: 'MITIGATED',
                  value: '${outcome.damageMitigatedByMutations.round()}',
                ),
                _StatBadge(
                  label: 'WEAKNESS BONUS',
                  value: '+${outcome.weaknessBonusDamage.round()}',
                ),
              ],
            ],
          ),
          const SizedBox(height: 10.0),
          for (final element in ElementType.values) ...[
            _ElementDamageBarRow(
              element: element,
              share: outcome.damageShareFor(element),
              damageAmount: outcome.damageByElement[element] ?? 0.0,
            ),
            const SizedBox(height: 6.0),
          ],
          const Divider(color: Color(0xFF1E293B)),
          if (outcome.triggeredDamageMutations.isEmpty &&
              outcome.triggeredBehavioralMutation == null)
            const Text(
              'No Hive mutations triggered during this run.',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
            )
          else ...[
            for (final id in outcome.triggeredDamageMutations)
              Padding(
                padding: const EdgeInsets.only(bottom: 4.0),
                child: Text(
                  '• ${MutationCatalog.damageSpec(id).displayName}: Adapted to high ${MutationCatalog.damageSpec(id).resistsElement.displayName} share — counter with ${MutationCatalog.damageSpec(id).weaknessElement.displayName}.',
                  style: const TextStyle(
                    color: Color(0xFFFECDD3),
                    fontSize: 11.5,
                  ),
                ),
              ),
            if (outcome.triggeredBehavioralMutation != null)
              Builder(
                builder: (context) {
                  final spec = MutationCatalog.behavioralSpec(
                    outcome.triggeredBehavioralMutation!,
                  );
                  return Text(
                    '• ${spec.displayName}: ${spec.triggerConditionSummary}. ${spec.counterSummary}',
                    style: const TextStyle(
                      color: Color(0xFFF5D0FE),
                      fontSize: 11.5,
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _ElementDamageBarRow extends StatelessWidget {
  const _ElementDamageBarRow({
    required this.element,
    required this.share,
    required this.damageAmount,
  });

  final ElementType element;
  final double share;
  final double damageAmount;

  @override
  Widget build(BuildContext context) {
    final accent = AegisHiveGame.colorForElement(element);
    final pct = (share * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: ElementBadge(element: element),
              ),
            ),
            Text(
              '${damageAmount.round()} ($pct%)',
              style: const TextStyle(
                color: Color(0xFFCBD5E1),
                fontSize: 11.0,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3.0),
        ClipRRect(
          borderRadius: BorderRadius.circular(4.0),
          child: LinearProgressIndicator(
            value: share,
            minHeight: 6.0,
            backgroundColor: const Color(0xFF1E293B),
            valueColor: AlwaysStoppedAnimation<Color>(accent),
          ),
        ),
      ],
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.0,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1B36),
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: const Color(0x4438BDF8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 10.0,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFFE6F1FF),
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDuration(double seconds) {
  final whole = math.max(0, seconds.round());
  final mins = whole ~/ 60;
  final secs = whole % 60;
  return '${mins}m ${secs.toString().padLeft(2, '0')}s';
}
