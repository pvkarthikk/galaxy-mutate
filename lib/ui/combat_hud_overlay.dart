import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/combat/run_state.dart';
import '../domain/combat/ultimate_skill.dart';
import '../domain/combat/wave_spec.dart';
import '../domain/draft/draft_card.dart';
import '../domain/hive/hive_evolution_engine.dart';
import '../domain/hive/mutations.dart';
import '../domain/tutorial/tutorial_catalog.dart';
import '../domain/weapons/weapon_catalog.dart';
import '../engine/aegis_hive_game.dart';
import 'card_draft_modal.dart';
import 'god_mode_lab_bar.dart';
import 'widgets/dev_performance_overlay.dart';
import 'widgets/tutorial_coach_banner.dart';
import 'widgets/weapon_glyph.dart';

/// Non-overlapping 9:16 Combat Arena layout separating the top command HUD,
/// unobstructed central Flame battlefield viewport, and bottom tactical dock.
class CombatArenaScaffold extends StatelessWidget {
  /// Creates a [CombatArenaScaffold] bound to [game].
  const CombatArenaScaffold({
    super.key,
    required this.game,
    this.gameWidgetKey,
    this.tutorialStage,
    this.onOpenCodex,
    this.onOpenFieldGuide,
    this.onUpdateSwarmConfig,
    this.onToggleGodMode,
    this.onToggleFloatingCallouts,
    this.onToggleReducedVfx,
    this.onToggleSound,
    this.onToggleHaptics,
    this.onExitToHub,
    this.onOpenDebrief,
  });

  /// Hosted Flame game instance.
  final AegisHiveGame game;

  /// Optional key forwarded to the hosted [GameWidget].
  final Key? gameWidgetKey;

  /// Optional Commander Academy lesson driving the coach banner.
  final TutorialStageSpec? tutorialStage;

  /// Optional callback opening the 10×10 Combo Codex screen.
  final VoidCallback? onOpenCodex;

  /// Optional callback opening the illustrated Field Guide & Training Hub.
  final VoidCallback? onOpenFieldGuide;

  /// Optional callback applying & persisting live Swarm wave adjustments.
  final ValueChanged<SwarmWaveConfig>? onUpdateSwarmConfig;

  /// Optional callback entering/exiting ephemeral God Mode.
  final VoidCallback? onToggleGodMode;

  /// Optional callback persisting/toggling floating callouts.
  final VoidCallback? onToggleFloatingCallouts;

  /// Optional callback persisting/toggling reduced-motion VFX mode.
  final VoidCallback? onToggleReducedVfx;

  /// Optional callback persisting/toggling procedural sound effects.
  final VoidCallback? onToggleSound;

  /// Optional callback persisting/toggling tactile haptics.
  final VoidCallback? onToggleHaptics;

  /// Optional callback exiting back to Command Hub.
  final VoidCallback? onExitToHub;

  /// Optional callback opening Post-Run Debrief directly on end-run modal.
  final VoidCallback? onOpenDebrief;

  @override
  Widget build(BuildContext context) {
    final isGodMode = game.isGodModeSession;
    return ValueListenableBuilder<RunState>(
      valueListenable: game.runStateNotifier,
      builder: (context, state, _) {
        return ValueListenableBuilder<List<DraftCard>?>(
          valueListenable: game.activeDraftOffer,
          builder: (context, offer, _) {
            return SafeArea(
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DecoratedBox(
                        key: const Key('combat_top_hud'),
                        decoration: BoxDecoration(
                          color: const Color(0xFF060C1D),
                          border: Border(
                            bottom: BorderSide(
                              color: isGodMode
                                  ? const Color(0xAAFFD166)
                                  : const Color(0x6638BDF8),
                              width: 1.0,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            8.0,
                            5.0,
                            8.0,
                            5.0,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _TopStatusBar(
                                state: state,
                                isGodMode: isGodMode,
                                canCallNextWave: game.canCallNextWaveEarly,
                                isWaveSpawningComplete:
                                    game.isWaveSpawningComplete,
                                onTogglePause: game.togglePause,
                                onToggleSpeed: game.toggleGameSpeed,
                                onCallNextWave: game.callNextWaveEarly,
                              ),
                              const SizedBox(height: 4.0),
                              ValueListenableBuilder<HiveScanState>(
                                valueListenable: game.hiveScanNotifier,
                                builder: (context, scan, _) {
                                  return _HiveScanStrip(
                                    scan: scan,
                                    onTapDamageChip: (id) =>
                                        _showDamageMutationDialog(context, id),
                                    onTapBehavioralChip: (id) =>
                                        _showBehavioralMutationDialog(
                                          context,
                                          id,
                                        ),
                                  );
                                },
                              ),
                              if (isGodMode) ...[
                                const SizedBox(height: 4.0),
                                GodModeLabBar(game: game),
                              ],
                              const SizedBox(height: 4.0),
                              ValueListenableBuilder<int>(
                                valueListenable: game.loadoutRevision,
                                builder: (context, _, _) {
                                  return _XpProgressBar(
                                    state: state,
                                    fusionReady:
                                        game.hasEligibleFusionAvailable,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: ClipRect(
                          key: const Key('combat_arena_viewport'),
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: GameWidget<AegisHiveGame>.controlled(
                                  key: gameWidgetKey,
                                  gameFactory: () => game,
                                ),
                              ),
                              Positioned(
                                top: 6.0,
                                left: 12.0,
                                right: 12.0,
                                child: IgnorePointer(
                                  child: ValueListenableBuilder<String?>(
                                    valueListenable: game.latestSynergyCallout,
                                    builder: (context, callout, _) {
                                      if (callout == null) {
                                        return const SizedBox.shrink();
                                      }
                                      return Center(
                                        child: _SynergyCalloutPill(
                                          label: callout,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              if (kDebugMode)
                                Positioned(
                                  top: 6.0,
                                  right: 8.0,
                                  child: DevPerformanceOverlay(game: game),
                                ),
                              if (tutorialStage != null)
                                Positioned(
                                  top: 8.0,
                                  left: 10.0,
                                  right: 10.0,
                                  child: TutorialCoachBanner(
                                    lesson: tutorialStage!,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      DecoratedBox(
                        key: const Key('combat_bottom_dock'),
                        decoration: BoxDecoration(
                          color: const Color(0xFF060C1D),
                          border: Border(
                            top: BorderSide(
                              color: isGodMode
                                  ? const Color(0xAAFFD166)
                                  : const Color(0x5538BDF8),
                              width: 1.0,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            8.0,
                            5.0,
                            8.0,
                            6.0,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ValueListenableBuilder<int>(
                                valueListenable: game.loadoutRevision,
                                builder: (context, _, _) {
                                  return _TurretSlotStrip(
                                    game: game,
                                    onSelectSlot: (slot) =>
                                        _openWeaponPicker(context, slot),
                                  );
                                },
                              ),
                              const SizedBox(height: 5.0),
                              ValueListenableBuilder<UltimateId?>(
                                valueListenable: game.bufferedUltimateNotifier,
                                builder: (context, bufferedUlt, _) {
                                  return _BottomThumbBar(
                                    state: state,
                                    bufferedUltimate: bufferedUlt,
                                    onTriggerOverdrive:
                                        game.triggerOverdrivePulse,
                                    onTriggerOrbital: game.triggerOrbitalSweep,
                                    onCyclePriority: game.cycleTargetPriority,
                                    onClearFocus: game.clearForceFocus,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isGodMode)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: const Color(0xAAFFD166),
                              width: 2.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (offer != null)
                    CardDraftModal(
                      cards: offer,
                      playerLevel: state.playerLevel,
                      rerollsRemaining: state.rerollsRemaining,
                      infiniteRerolls: state.infiniteRerolls,
                      onSelectCard: game.selectDraftCard,
                      onReroll: game.rerollDraftOffer,
                    )
                  else if (state.isPaused && state.status == RunStatus.active)
                    _PauseModal(
                      isGodMode: isGodMode,
                      floatingCalloutsNotifier: game.floatingCalloutsEnabled,
                      reducedVfxNotifier: game.reducedVfxEnabled,
                      soundEnabledNotifier: game.soundEnabledNotifier,
                      hapticsEnabledNotifier: game.hapticsEnabledNotifier,
                      swarmConfigNotifier: game.swarmConfigNotifier,
                      onResume: () => game.setPaused(false),
                      onRestart: game.restartRun,
                      onToggleCallouts:
                          onToggleFloatingCallouts ??
                          game.toggleFloatingCallouts,
                      onToggleReducedVfx:
                          onToggleReducedVfx ?? game.toggleReducedVfx,
                      onToggleSound: onToggleSound ?? game.toggleSound,
                      onToggleHaptics: onToggleHaptics ?? game.toggleHaptics,
                      onUpdateSwarmConfig:
                          onUpdateSwarmConfig ?? game.updateLiveSwarmConfig,
                      onOpenCodex: onOpenCodex,
                      onOpenFieldGuide: onOpenFieldGuide,
                      onToggleGodMode: onToggleGodMode,
                      onExitToHub: onExitToHub,
                    )
                  else if (state.status != RunStatus.active)
                    _EndRunModal(
                      state: state,
                      onRestart: game.restartRun,
                      onOpenDebrief: onOpenDebrief,
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showDamageMutationDialog(
    BuildContext context,
    DamageMutationId id,
  ) async {
    final spec = MutationCatalog.damageSpec(id);
    final cfg = game.hiveEngine.config;
    final resistPct = (cfg.resistancePercent * 100).round();
    final weakPct = (cfg.weaknessBonusPercent * 100).round();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF0A1328),
          title: Text(
            spec.displayName,
            style: const TextStyle(
              color: Color(0xFFFFB703),
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Resists: ${spec.resistsElement.displayName} (-$resistPct%)',
                style: const TextStyle(color: Color(0xFFFB7185)),
              ),
              const SizedBox(height: 6.0),
              Text(
                'Weakness: ${spec.weaknessElement.displayName} (+$weakPct%)',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8.0),
              Text(
                spec.tradeOffSummary,
                style: const TextStyle(color: Color(0xFFCBD5E1)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('CLOSE'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showBehavioralMutationDialog(
    BuildContext context,
    BehavioralMutationId id,
  ) async {
    final spec = MutationCatalog.behavioralSpec(id);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF0A1328),
          title: Text(
            spec.displayName,
            style: const TextStyle(
              color: Color(0xFFE879F9),
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                spec.behaviorSummary,
                style: const TextStyle(color: Color(0xFFE6F1FF)),
              ),
              const SizedBox(height: 8.0),
              Text(
                'Counter: ${spec.counterSummary}',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('CLOSE'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openWeaponPicker(BuildContext context, int slotIndex) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0A1328),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (sheetContext) {
        final equipped = game.equippedTurrets[slotIndex];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'TURRET SLOT T${slotIndex + 1}',
                      style: const TextStyle(
                        color: Color(0xFFE6F1FF),
                        fontSize: 15.0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    if (equipped != null && equipped.level < 5)
                      FilledButton.tonal(
                        onPressed: () {
                          game.upgradeTurret(slotIndex);
                          game.activateAllEligibleFusions();
                          Navigator.of(sheetContext).pop();
                        },
                        child: Text('UPGRADE -> Lv.${equipped.level + 1}'),
                      ),
                    if (equipped != null) ...[
                      const SizedBox(width: 6.0),
                      OutlinedButton(
                        onPressed: () {
                          game.removeTurret(slotIndex);
                          Navigator.of(sheetContext).pop();
                        },
                        child: const Text('CLEAR'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10.0),
                Wrap(
                  spacing: 8.0,
                  runSpacing: 8.0,
                  children: WeaponCatalog.all
                      .map((WeaponDefinition def) {
                        final accent = AegisHiveGame.colorForElement(
                          def.element,
                        );
                        final isSelected = equipped?.definition.id == def.id;
                        return ActionChip(
                          avatar: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xFF071024),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: accent.withValues(alpha: 0.7),
                              ),
                            ),
                            child: Center(
                              child: WeaponGlyph(
                                weaponId: def.id,
                                accentColor: accent,
                                size: 20.0,
                              ),
                            ),
                          ),
                          label: Text(
                            def.displayName,
                            style: TextStyle(
                              color: isSelected
                                  ? const Color(0xFFFFD166)
                                  : const Color(0xFFE6F1FF),
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          backgroundColor: const Color(0xFF102042),
                          side: BorderSide(
                            color: isSelected
                                ? const Color(0xFFFFD166)
                                : accent,
                          ),
                          onPressed: () {
                            final nextLevel = equipped?.level ?? 2;
                            game.equipTurret(
                              slotIndex,
                              def.id,
                              level: nextLevel,
                            );
                            game.activateAllEligibleFusions();
                            Navigator.of(sheetContext).pop();
                          },
                        );
                      })
                      .toList(growable: false),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TopStatusBar extends StatelessWidget {
  const _TopStatusBar({
    required this.state,
    required this.isGodMode,
    required this.canCallNextWave,
    required this.isWaveSpawningComplete,
    required this.onTogglePause,
    required this.onToggleSpeed,
    required this.onCallNextWave,
  });

  final RunState state;
  final bool isGodMode;
  final bool canCallNextWave;
  final bool isWaveSpawningComplete;
  final VoidCallback onTogglePause;
  final VoidCallback onToggleSpeed;
  final VoidCallback onCallNextWave;

  @override
  Widget build(BuildContext context) {
    final bossBadge = _bossTagForWave(state.currentWave);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 3.5),
      decoration: BoxDecoration(
        color: const Color(0xFF0B152C),
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(
          color: isGodMode ? const Color(0xAAFFD166) : const Color(0x5538BDF8),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onTogglePause,
            tooltip: 'Pause',
            icon: Icon(
              state.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              size: 17.0,
            ),
            style: IconButton.styleFrom(
              foregroundColor: const Color(0xFF9EE8FF),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: const Size(26.0, 26.0),
              padding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(width: 4.0),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isGodMode) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5.0,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x33FFD166),
                        borderRadius: BorderRadius.circular(5.0),
                        border: Border.all(color: const Color(0xCCFFD166)),
                      ),
                      child: const Text(
                        '[LAB*]',
                        style: TextStyle(
                          color: Color(0xFFFFD166),
                          fontSize: 9.0,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4.0),
                  ],
                  Text(
                    'WAVE ${state.currentWave} / ${state.totalWaves}',
                    style: const TextStyle(
                      color: Color(0xFFE6F1FF),
                      fontSize: 12.0,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                  if (bossBadge != null) ...[
                    const SizedBox(width: 4.0),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5.0,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x33FBBF24),
                        borderRadius: BorderRadius.circular(5.0),
                        border: Border.all(color: const Color(0xAAFBBF24)),
                      ),
                      child: Text(
                        bossBadge,
                        style: const TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 9.0,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 6.0),
          _VitalBadge(
            label: 'SHD',
            value: state.domeShield.ceil(),
            color: const Color(0xFF38BDF8),
          ),
          const SizedBox(width: 6.0),
          _VitalBadge(
            label: 'HP',
            value: state.domeHp.ceil(),
            color: const Color(0xFF34D399),
          ),
          const SizedBox(width: 6.0),
          _VitalBadge(
            label: 'K',
            value: state.enemiesDefeated,
            color: const Color(0xFFE6F1FF),
          ),
          const SizedBox(width: 6.0),
          OutlinedButton(
            onPressed: onToggleSpeed,
            style: OutlinedButton.styleFrom(
              foregroundColor: state.gameSpeedMultiplier > 1.5
                  ? const Color(0xFFFFD166)
                  : const Color(0xFF9EE8FF),
              side: BorderSide(
                color: state.gameSpeedMultiplier > 1.5
                    ? const Color(0xAAFFD166)
                    : const Color(0x6638BDF8),
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: const Size(32.0, 24.0),
              padding: const EdgeInsets.symmetric(
                horizontal: 6.0,
                vertical: 2.0,
              ),
            ),
            child: Text(
              '${state.gameSpeedMultiplier.toInt()}x',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (canCallNextWave) ...[
            const SizedBox(width: 4.0),
            Tooltip(
              message: isWaveSpawningComplete
                  ? 'Send Next Wave (+Scrap Bounty & -2.5s Ult CD)'
                  : 'Send Next Wave Early (+Scrap Bounty & -2.5s Ult CD)',
              child: OutlinedButton(
                key: const Key('hud_btn_next_wave'),
                onPressed: onCallNextWave,
                style: OutlinedButton.styleFrom(
                  backgroundColor: isWaveSpawningComplete
                      ? const Color(0x33FFD166)
                      : null,
                  foregroundColor: isWaveSpawningComplete
                      ? const Color(0xFFFFD166)
                      : const Color(0xFF34D399),
                  side: BorderSide(
                    color: isWaveSpawningComplete
                        ? const Color(0xDDFFD166)
                        : const Color(0x9934D399),
                    width: isWaveSpawningComplete ? 1.4 : 1.0,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(28.0, 24.0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5.0,
                    vertical: 2.0,
                  ),
                ),
                child: const Text(
                  '+W',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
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

class _HiveScanStrip extends StatelessWidget {
  const _HiveScanStrip({
    required this.scan,
    required this.onTapDamageChip,
    required this.onTapBehavioralChip,
  });

  final HiveScanState scan;
  final ValueChanged<DamageMutationId> onTapDamageChip;
  final ValueChanged<BehavioralMutationId> onTapBehavioralChip;

  @override
  Widget build(BuildContext context) {
    final projectedText = !scan.enabled
        ? 'HIVE OFF'
        : scan.projectedDamageMutation == null
        ? 'HIVE SCANNING...'
        : 'ADAPTING: ${MutationCatalog.damageSpec(scan.projectedDamageMutation!).displayName.toUpperCase()}';

    final hasMutations =
        scan.activeDamageMutations.isNotEmpty ||
        scan.activeBehavioralMutation != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1226),
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: const Color(0x44FB7185)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.radar_rounded,
                size: 12.0,
                color: Color(0xFFFB7185),
              ),
              const SizedBox(width: 4.0),
              Expanded(
                child: Text(
                  projectedText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFDA4AF),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              if (scan.enabled && scan.wavesUntilNextMutation > 0)
                Text(
                  'W+${scan.wavesUntilNextMutation}',
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3.0),
          ClipRRect(
            borderRadius: BorderRadius.circular(4.0),
            child: LinearProgressIndicator(
              value: scan.scanProgress,
              minHeight: 3.5,
              backgroundColor: const Color(0xFF1E293B),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFFFB7185),
              ),
            ),
          ),
          if (hasMutations) ...[
            const SizedBox(height: 4.0),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final id in scan.activeDamageMutations) ...[
                    _MutationBadgePill(
                      label: MutationCatalog.damageSpec(id).displayName,
                      bgColor: const Color(0xFF2B1220),
                      borderColor: const Color(0xAAFB7185),
                      textColor: const Color(0xFFFECDD3),
                      onTap: () => onTapDamageChip(id),
                    ),
                    const SizedBox(width: 5.0),
                  ],
                  if (scan.activeBehavioralMutation != null)
                    _MutationBadgePill(
                      label: MutationCatalog.behavioralSpec(
                        scan.activeBehavioralMutation!,
                      ).displayName,
                      bgColor: const Color(0xFF281238),
                      borderColor: const Color(0xAAE879F9),
                      textColor: const Color(0xFFF5D0FE),
                      onTap: () =>
                          onTapBehavioralChip(scan.activeBehavioralMutation!),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MutationBadgePill extends StatelessWidget {
  const _MutationBadgePill({
    required this.label,
    required this.bgColor,
    required this.borderColor,
    required this.textColor,
    required this.onTap,
  });

  final String label;
  final Color bgColor;
  final Color borderColor;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(6.0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7.0, vertical: 2.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6.0),
            border: Border.all(color: borderColor, width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 5.0,
                height: 5.0,
                decoration: BoxDecoration(
                  color: borderColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4.0),
              Text(
                label,
                style: TextStyle(
                  color: textColor,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _XpProgressBar extends StatelessWidget {
  const _XpProgressBar({required this.state, required this.fusionReady});

  final RunState state;
  final bool fusionReady;

  static Color _streakColor(int tier) {
    return switch (tier) {
      >= 4 => const Color(0xFFFF8FAB),
      3 => const Color(0xFFFFD166),
      2 => const Color(0xFF34D399),
      _ => const Color(0xFF38BDF8),
    };
  }

  @override
  Widget build(BuildContext context) {
    final streak = state.comboStreak;
    final showStreak = streak.count >= 2;
    final streakColor = _streakColor(streak.tier);
    final accent = fusionReady
        ? const Color(0xFFFFD166)
        : (streak.tier >= 3 ? streakColor : const Color(0xFF38BDF8));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1226),
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(
          color: accent.withValues(
            alpha: fusionReady || streak.tier >= 2 ? 0.9 : 0.4,
          ),
        ),
      ),
      child: Row(
        children: [
          Text(
            'LV.${state.playerLevel}',
            style: TextStyle(
              color: accent,
              fontSize: 10.0,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (showStreak) ...[
            const SizedBox(width: 5.0),
            Container(
              key: const Key('hud_combo_streak_badge'),
              padding: const EdgeInsets.symmetric(
                horizontal: 4.5,
                vertical: 0.5,
              ),
              decoration: BoxDecoration(
                color: streakColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(4.0),
                border: Border.all(color: streakColor.withValues(alpha: 0.85)),
              ),
              child: Text(
                streak.tier > 0
                    ? 'x${streak.count} ${streak.tierLabel}'
                    : 'x${streak.count}',
                style: TextStyle(
                  color: streakColor,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ],
          const SizedBox(width: 6.0),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4.0),
              child: LinearProgressIndicator(
                value: state.xpProgress,
                minHeight: 4.5,
                backgroundColor: const Color(0xFF1E293B),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ),
          const SizedBox(width: 6.0),
          Text(
            fusionReady
                ? 'FUSION READY'
                : '${state.currentLevelXp}/${state.xpToNextLevel} XP',
            style: TextStyle(
              color: fusionReady
                  ? const Color(0xFFFFD166)
                  : const Color(0xFF94A3B8),
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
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
            fontSize: 10.0,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          '$value',
          style: TextStyle(
            color: color,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _SynergyCalloutPill extends StatelessWidget {
  const _SynergyCalloutPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 3.5),
      decoration: BoxDecoration(
        color: const Color(0xDD1A1438),
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(color: const Color(0xAAFFD166)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFFFFD166),
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _TurretSlotStrip extends StatelessWidget {
  const _TurretSlotStrip({required this.game, required this.onSelectSlot});

  final AegisHiveGame game;
  final ValueChanged<int> onSelectSlot;

  @override
  Widget build(BuildContext context) {
    final turrets = game.equippedTurrets;
    final fusedSlots = <int>{
      for (final link in game.activeFusionSlotLinks) ...<int>[
        link.slotA,
        link.slotB,
      ],
    };

    return Row(
      children: List<Widget>.generate(4, (slot) {
        final turret = turrets[slot];
        final isFused = fusedSlots.contains(slot);
        final accent = turret == null
            ? const Color(0xFF475569)
            : AegisHiveGame.colorForElement(turret.definition.element);
        final borderColor = isFused
            ? const Color(0xDDFFD166)
            : accent.withValues(alpha: turret == null ? 0.45 : 0.85);

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.5),
            child: Material(
              color: turret == null
                  ? const Color(0xFF0A1124)
                  : const Color(0xFF0D1B36),
              borderRadius: BorderRadius.circular(8.0),
              child: InkWell(
                onTap: () => onSelectSlot(slot),
                borderRadius: BorderRadius.circular(8.0),
                child: Container(
                  height: 30.0,
                  padding: const EdgeInsets.symmetric(horizontal: 5.0),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8.0),
                    border: Border.all(
                      color: borderColor,
                      width: isFused ? 1.4 : 1.0,
                    ),
                  ),
                  child: turret == null
                      ? Center(
                          child: Text(
                            '+ T${slot + 1}',
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              WeaponGlyph(
                                weaponId: turret.definition.id,
                                accentColor: accent,
                                size: 17.0,
                                isJammed: turret.isJammed,
                              ),
                              const SizedBox(width: 4.0),
                              Text(
                                '${turret.definition.shortCode} Lv.${turret.level}',
                                style: TextStyle(
                                  color: isFused
                                      ? const Color(0xFFFFE58F)
                                      : accent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _BottomThumbBar extends StatelessWidget {
  const _BottomThumbBar({
    required this.state,
    required this.bufferedUltimate,
    required this.onTriggerOverdrive,
    required this.onTriggerOrbital,
    required this.onCyclePriority,
    required this.onClearFocus,
  });

  final RunState state;
  final UltimateId? bufferedUltimate;
  final VoidCallback onTriggerOverdrive;
  final VoidCallback onTriggerOrbital;
  final VoidCallback onCyclePriority;
  final VoidCallback onClearFocus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: _UltimateThumbButton(
            ult: state.overdriveUlt,
            icon: Icons.bolt_rounded,
            accent: const Color(0xFF38BDF8),
            isBuffered: bufferedUltimate == UltimateId.overdrivePulse,
            onPressed: onTriggerOverdrive,
          ),
        ),
        const SizedBox(width: 6.0),
        Expanded(
          flex: 4,
          child: Material(
            color: const Color(0xFF0E1D3A),
            borderRadius: BorderRadius.circular(12.0),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: onCyclePriority,
                    borderRadius: BorderRadius.circular(12.0),
                    child: Container(
                      height: 34.0,
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12.0),
                        border: Border.all(color: const Color(0x8838BDF8)),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.gps_fixed_rounded,
                                size: 13.0,
                                color: Color(0xFF9EE8FF),
                              ),
                              const SizedBox(width: 4.0),
                              Text(
                                'TARGET: ${state.targetPriority.displayName.toUpperCase()}',
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  color: Color(0xFF9EE8FF),
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (state.forcedTargetEnemyId != null) ...[
                  const SizedBox(width: 4.0),
                  InkWell(
                    onTap: onClearFocus,
                    borderRadius: BorderRadius.circular(10.0),
                    child: Container(
                      height: 34.0,
                      padding: const EdgeInsets.symmetric(horizontal: 7.0),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2B210B),
                        borderRadius: BorderRadius.circular(10.0),
                        border: Border.all(color: const Color(0xAAFFD166)),
                      ),
                      child: const Center(
                        child: Text(
                          'FOCUS',
                          style: TextStyle(
                            color: Color(0xFFFFD166),
                            fontSize: 10.0,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 6.0),
        Expanded(
          flex: 3,
          child: _UltimateThumbButton(
            ult: state.orbitalUlt,
            icon: Icons.health_and_safety_rounded,
            accent: const Color(0xFF34D399),
            isBuffered: bufferedUltimate == UltimateId.orbitalRepair,
            onPressed: onTriggerOrbital,
          ),
        ),
      ],
    );
  }
}

class _UltimateThumbButton extends StatelessWidget {
  const _UltimateThumbButton({
    required this.ult,
    required this.icon,
    required this.accent,
    required this.isBuffered,
    required this.onPressed,
  });

  final UltimateState ult;
  final IconData icon;
  final Color accent;
  final bool isBuffered;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ready = ult.isReady;
    final canBuffer =
        !ready &&
        ult.remainingCooldownSeconds <=
            AegisHiveGame.ultimateInputBufferSeconds;
    final activeBorder = ready || isBuffered;

    return Material(
      color: activeBorder ? const Color(0xFF0E2242) : const Color(0xFF0A1328),
      borderRadius: BorderRadius.circular(12.0),
      child: InkWell(
        onTap: (ready || canBuffer) ? onPressed : null,
        borderRadius: BorderRadius.circular(12.0),
        child: Container(
          height: 34.0,
          padding: const EdgeInsets.symmetric(horizontal: 7.0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12.0),
            border: Border.all(
              color: isBuffered
                  ? const Color(0xFFFFD166)
                  : (ready ? accent : const Color(0x4464748B)),
              width: activeBorder ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 18.0,
                height: 18.0,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: ult.cooldownProgress,
                      strokeWidth: 2.2,
                      backgroundColor: const Color(0xFF1E293B),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isBuffered
                            ? const Color(0xFFFFD166)
                            : (ready ? accent : const Color(0xFF64748B)),
                      ),
                    ),
                    Icon(
                      icon,
                      size: 11.0,
                      color: isBuffered
                          ? const Color(0xFFFFD166)
                          : (ready ? accent : const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 5.0),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    isBuffered
                        ? 'QUEUED'
                        : (ready
                              ? ult.shortLabel
                              : '${ult.remainingCooldownSeconds.ceil()}s'),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: isBuffered
                          ? const Color(0xFFFFD166)
                          : (ready ? accent : const Color(0xFF94A3B8)),
                      fontSize: 10.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PauseModal extends StatelessWidget {
  const _PauseModal({
    required this.isGodMode,
    required this.floatingCalloutsNotifier,
    required this.reducedVfxNotifier,
    required this.soundEnabledNotifier,
    required this.hapticsEnabledNotifier,
    required this.swarmConfigNotifier,
    required this.onResume,
    required this.onRestart,
    required this.onToggleCallouts,
    required this.onToggleReducedVfx,
    required this.onToggleSound,
    required this.onToggleHaptics,
    required this.onUpdateSwarmConfig,
    this.onOpenCodex,
    this.onOpenFieldGuide,
    this.onToggleGodMode,
    this.onExitToHub,
  });

  final bool isGodMode;
  final ValueNotifier<bool> floatingCalloutsNotifier;
  final ValueNotifier<bool> reducedVfxNotifier;
  final ValueNotifier<bool> soundEnabledNotifier;
  final ValueNotifier<bool> hapticsEnabledNotifier;
  final ValueNotifier<SwarmWaveConfig> swarmConfigNotifier;
  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onToggleCallouts;
  final VoidCallback onToggleReducedVfx;
  final VoidCallback onToggleSound;
  final VoidCallback onToggleHaptics;
  final ValueChanged<SwarmWaveConfig> onUpdateSwarmConfig;
  final VoidCallback? onOpenCodex;
  final VoidCallback? onOpenFieldGuide;
  final VoidCallback? onToggleGodMode;
  final VoidCallback? onExitToHub;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xAA040712),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Container(
            width: 280.0,
            padding: const EdgeInsets.all(18.0),
            decoration: BoxDecoration(
              color: const Color(0xEE0B142A),
              borderRadius: BorderRadius.circular(16.0),
              border: Border.all(
                color: isGodMode
                    ? const Color(0xFFFFD166)
                    : const Color(0xFF38BDF8),
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'PAUSED',
                  style: TextStyle(
                    color: Color(0xFF9EE8FF),
                    fontSize: 20.0,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 14.0),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onResume,
                    child: const Text('RESUME'),
                  ),
                ),
                const SizedBox(height: 8.0),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onRestart,
                    child: const Text('RESTART'),
                  ),
                ),
                const SizedBox(height: 8.0),
                Row(
                  children: [
                    Expanded(
                      child: ValueListenableBuilder<bool>(
                        valueListenable: soundEnabledNotifier,
                        builder: (context, soundOn, _) {
                          return OutlinedButton(
                            key: const Key('pause_btn_sound'),
                            onPressed: onToggleSound,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.0,
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(soundOn ? 'SFX: ON' : 'SFX: OFF'),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 6.0),
                    Expanded(
                      child: ValueListenableBuilder<bool>(
                        valueListenable: hapticsEnabledNotifier,
                        builder: (context, hapticsOn, _) {
                          return OutlinedButton(
                            key: const Key('pause_btn_haptics'),
                            onPressed: onToggleHaptics,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.0,
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                hapticsOn ? 'HAPTICS: ON' : 'HAPTICS: OFF',
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8.0),
                ValueListenableBuilder<bool>(
                  valueListenable: floatingCalloutsNotifier,
                  builder: (context, calloutsOn, _) {
                    return SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        key: const Key('pause_btn_callouts'),
                        onPressed: onToggleCallouts,
                        child: Text(
                          calloutsOn ? 'CALLOUTS: ON' : 'CALLOUTS: OFF',
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8.0),
                ValueListenableBuilder<bool>(
                  valueListenable: reducedVfxNotifier,
                  builder: (context, reducedVfxOn, _) {
                    return SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        key: const Key('pause_btn_reduced_vfx'),
                        onPressed: onToggleReducedVfx,
                        child: Text(
                          reducedVfxOn ? 'REDUCED VFX: ON' : 'REDUCED VFX: OFF',
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8.0),
                ValueListenableBuilder<SwarmWaveConfig>(
                  valueListenable: swarmConfigNotifier,
                  builder: (context, swarm, _) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'SWARM DENSITY (LIVE)',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 10.0,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 4.0),
                        Wrap(
                          spacing: 4.0,
                          runSpacing: 4.0,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final d in const <double>[
                              0.5,
                              1.0,
                              1.5,
                              2.0,
                              3.0,
                            ])
                              ChoiceChip(
                                key: Key('pause_swarm_${(d * 100).round()}'),
                                label: Text(
                                  '${d.toStringAsFixed(1)}x',
                                  style: const TextStyle(
                                    fontSize: 10.0,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                selected:
                                    (swarm.swarmDensityMultiplier - d).abs() <
                                    0.05,
                                selectedColor: const Color(0xFF38BDF8),
                                backgroundColor: const Color(0xFF0E1B36),
                                labelStyle: TextStyle(
                                  color:
                                      (swarm.swarmDensityMultiplier - d).abs() <
                                          0.05
                                      ? const Color(0xFF050814)
                                      : const Color(0xFFE2E8F0),
                                ),
                                side: const BorderSide(
                                  color: Color(0x5538BDF8),
                                ),
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) => onUpdateSwarmConfig(
                                  swarm.copyWith(swarmDensityMultiplier: d),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                if (onOpenCodex != null) ...[
                  const SizedBox(height: 8.0),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: onOpenCodex,
                      child: const Text('COMBO CODEX'),
                    ),
                  ),
                ],
                if (onOpenFieldGuide != null) ...[
                  const SizedBox(height: 8.0),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const Key('pause_btn_field_guide'),
                      onPressed: onOpenFieldGuide,
                      child: const Text('FIELD GUIDE'),
                    ),
                  ),
                ],
                if (onExitToHub != null) ...[
                  const SizedBox(height: 8.0),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: onExitToHub,
                      child: const Text('COMMAND HUB'),
                    ),
                  ),
                ],
                if (onToggleGodMode != null) ...[
                  const SizedBox(height: 10.0),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: onToggleGodMode,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFFD166),
                        side: const BorderSide(color: Color(0xAAFFD166)),
                      ),
                      child: Text(
                        isGodMode ? 'EXIT GOD MODE' : 'ENTER GOD MODE',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4.0),
                  const Text(
                    'Session-only — progress not saved',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EndRunModal extends StatelessWidget {
  const _EndRunModal({
    required this.state,
    required this.onRestart,
    this.onOpenDebrief,
  });

  final RunState state;
  final VoidCallback onRestart;
  final VoidCallback? onOpenDebrief;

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
              if (onOpenDebrief != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onOpenDebrief,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: const Color(0xFF050814),
                    ),
                    child: const Text(
                      'VIEW DEBRIEF',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 8.0),
              ],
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
