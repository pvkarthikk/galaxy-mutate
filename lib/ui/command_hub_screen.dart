import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/app_update_controller.dart';
import '../data/session_controller.dart';
import '../domain/combat/wave_spec.dart';
import '../domain/progression/combo_codex.dart';
import '../domain/progression/daily_challenge.dart';
import '../domain/progression/meta_upgrades.dart';
import '../domain/progression/next_goal_tracker.dart';
import '../domain/progression/player_profile.dart';
import '../domain/progression/stage_catalog.dart';
import '../domain/tutorial/tutorial_catalog.dart';
import '../domain/update/app_update_models.dart';
import '../domain/weapons/weapon_catalog.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';
import 'combat_screen.dart';
import 'combo_codex_screen.dart';
import 'field_guide_screen.dart';
import 'hive_config_screen.dart';
import 'stats_dashboard_screen.dart';

/// Screen 1: Command Hub coordinating stage selection, hangar upgrades,
/// Hive config, 10×10 Combo Codex, self-updates, and ephemeral God Mode entry.
class CommandHubScreen extends StatelessWidget {
  /// Creates a [CommandHubScreen] bound to [sessionController].
  const CommandHubScreen({
    super.key,
    required this.sessionController,
    this.updateController,
    this.combatGameFactory,
  });

  /// Coordinates normal persistent saves and ephemeral God Mode state.
  final SessionController sessionController;

  /// Optional controller managing GitHub Releases in-app APK self-updates.
  final AppUpdateController? updateController;

  /// Optional custom game factory passed down to [CombatScreen] in tests.
  final AegisHiveGame Function()? combatGameFactory;

  @override
  Widget build(BuildContext context) {
    final notifier = Listenable.merge([sessionController, ?updateController]);
    return AnimatedBuilder(
      animation: notifier,
      builder: (context, _) {
        final profile = sessionController.profile;
        final isGodMode = sessionController.isGodMode;
        final stage = StageCatalog.stageFor(profile.selectedStage);
        final activeUpdater = updateController;
        final updateState = activeUpdater?.state;
        final nextGoal = NextGoalTracker.computeNextGoal(profile);

        return Scaffold(
          backgroundColor: AegisHiveGame.spaceBackgroundColor,
          body: DecoratedBox(
            decoration: isGodMode
                ? BoxDecoration(
                    border: Border.all(
                      color: const Color(0xAAFFD166),
                      width: 2.0,
                    ),
                  )
                : const BoxDecoration(),
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(14.0),
                children: [
                  _HubHeader(profile: profile, isGodMode: isGodMode),
                  if (sessionController.lastStorageError != null) ...[
                    const SizedBox(height: 8.0),
                    _StorageWarningCard(
                      onDismiss: sessionController.clearStorageError,
                    ),
                  ],
                  if (activeUpdater != null &&
                      updateState != null &&
                      updateState.shouldShowBanner) ...[
                    const SizedBox(height: 8.0),
                    _AppUpdateBannerCard(
                      controller: activeUpdater,
                      updateState: updateState,
                    ),
                  ],
                  const SizedBox(height: 12.0),
                  _StageSelectorCard(
                    profile: profile,
                    selectedStage: stage,
                    onSelectStage: sessionController.selectStage,
                  ),
                  const SizedBox(height: 12.0),
                  FilledButton.icon(
                    key: const Key('hub_deploy_btn'),
                    onPressed: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => CombatScreen(
                            sessionController: sessionController,
                            gameFactory: combatGameFactory,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.rocket_launch_rounded),
                    label: Text(
                      isGodMode
                          ? 'LAUNCH COMBO LAB (STAGE ${stage.stageNumber})'
                          : 'DEPLOY STAGE ${stage.stageNumber} — ${stage.sectorTag}',
                      style: const TextStyle(
                        fontSize: 14.0,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: isGodMode
                          ? const Color(0xFFFFD166)
                          : const Color(0xFF38BDF8),
                      foregroundColor: const Color(0xFF050814),
                      padding: const EdgeInsets.symmetric(vertical: 14.0),
                    ),
                  ),
                  if (nextGoal != null && !profile.shouldHighlightTutorial) ...[
                    const SizedBox(height: 10.0),
                    _HubNextGoalBannerCard(
                      goal: nextGoal,
                      onTap: () => _openGoalTarget(context, nextGoal),
                    ),
                  ],
                  const SizedBox(height: 10.0),
                  _HubNavCard(
                    cardKey: const Key('hub_upgrades_btn'),
                    icon: Icons.memory_rounded,
                    title: 'UPGRADES & CHIPS',
                    subtitle:
                        'Equipped Chips: ${profile.equippedChips.length}/${MetaProgressionCatalog.maxEquippedChips} • Weapons: ${profile.unlockedWeapons.length}/10',
                    accent: const Color(0xFF34D399),
                    onTap: () => _openUpgradesDrawer(context),
                  ),
                  const SizedBox(height: 8.0),
                  _HubNavCard(
                    cardKey: const Key('hub_hive_config_btn'),
                    icon: Icons.biotech_rounded,
                    title: 'HIVE CONFIG',
                    subtitle:
                        'Preset: ${profile.hiveConfig.preset.name.toUpperCase()} • ${profile.hiveConfig.triggerIntervalWaves}W cadence',
                    accent: const Color(0xFFFB7185),
                    onTap: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => HiveConfigScreen(
                            sessionController: sessionController,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8.0),
                  _HubNavCard(
                    cardKey: const Key('hub_codex_btn'),
                    icon: Icons.grid_view_rounded,
                    title: 'COMBO CODEX',
                    subtitle:
                        '${profile.discoveredFusions.length} / ${ComboCodexView.totalPairs} pairwise fusions discovered',
                    accent: const Color(0xFFFFD166),
                    onTap: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => ComboCodexScreen(
                            discoveredFusions: profile.discoveredFusions,
                            isGodMode: isGodMode,
                          ),
                        ),
                      );
                    },
                  ),
                  if (profile.shouldHighlightTutorial) ...[
                    const SizedBox(height: 8.0),
                    _AcademyHighlightCard(
                      completedCount: profile.completedTutorials.length,
                      onStartT1: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => CombatScreen(
                              sessionController: sessionController,
                              tutorialStage: TutorialCatalog.specFor(
                                TutorialLessonId.weaponsAndTargeting,
                              ),
                              gameFactory: combatGameFactory,
                            ),
                          ),
                        );
                      },
                      onOpenGuide: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => FieldGuideScreen(
                              sessionController: sessionController,
                              combatGameFactory: combatGameFactory,
                            ),
                          ),
                        );
                      },
                      onDismiss: sessionController.dismissTutorialBanner,
                    ),
                    if (nextGoal != null) ...[
                      const SizedBox(height: 8.0),
                      _HubNextGoalBannerCard(
                        goal: nextGoal,
                        onTap: () => _openGoalTarget(context, nextGoal),
                      ),
                    ],
                  ],
                  const SizedBox(height: 8.0),
                  _HubNavCard(
                    cardKey: const Key('hub_field_guide_btn'),
                    icon: Icons.school_rounded,
                    title: 'TUTORIAL & FIELD GUIDE',
                    subtitle:
                        '${profile.completedTutorials.length}/3 drills • Weapons, Fusions & Enemies',
                    accent: const Color(0xFF34D399),
                    onTap: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => FieldGuideScreen(
                            sessionController: sessionController,
                            combatGameFactory: combatGameFactory,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8.0),
                  _HubSwarmControlCard(
                    stageNumber: profile.selectedStage,
                    swarmConfig: profile.swarmConfig,
                    onSelectDensity: (density) {
                      sessionController.updateSwarmConfig(
                        profile.swarmConfig.copyWith(
                          swarmDensityMultiplier: density,
                        ),
                      );
                    },
                    onOpenAdvanced: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => HiveConfigScreen(
                            sessionController: sessionController,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8.0),
                  Builder(
                    builder: (context) {
                      final daily = DailyChallengeCatalog.forDate(
                        DateTime.now(),
                      );
                      final clearedToday = profile.analytics.completedDailyDates
                          .contains(daily.dateKey);
                      return _HubNavCard(
                        cardKey: const Key('hub_daily_challenge_btn'),
                        icon: Icons.today_rounded,
                        title: clearedToday
                            ? 'DAILY CHALLENGE • CLEARED'
                            : 'DAILY CHALLENGE',
                        subtitle:
                            '${daily.title} • Stage ${daily.stageNumber} • Seed #${daily.seed}',
                        accent: clearedToday
                            ? const Color(0xFF34D399)
                            : const Color(0xFFA78BFA),
                        onTap: () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => CombatScreen(
                                sessionController: sessionController,
                                dailyChallenge: daily,
                                gameFactory: combatGameFactory,
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 8.0),
                  Builder(
                    builder: (context) {
                      final fav = profile.analytics.favoriteWeapon;
                      final favLabel = fav == null
                          ? 'None yet'
                          : WeaponCatalog.definitionFor(fav).displayName;
                      return _HubNavCard(
                        cardKey: const Key('hub_stats_btn'),
                        icon: Icons.analytics_rounded,
                        title: 'COMMAND STATS & HISTORY',
                        subtitle:
                            '${profile.totalRunsPlayed} runs • ${profile.analytics.totalEnemiesDefeated} kills • Top: $favLabel',
                        accent: const Color(0xFF38BDF8),
                        onTap: () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  StatsDashboardScreen(profile: profile),
                            ),
                          );
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 12.0),
                  Material(
                    color: isGodMode
                        ? const Color(0xEE1F1707)
                        : const Color(0xEE0A1328),
                    borderRadius: BorderRadius.circular(12.0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12.0,
                        vertical: 6.0,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12.0),
                        border: Border.all(
                          color: isGodMode
                              ? const Color(0xFFFFD166)
                              : const Color(0x55FFD166),
                        ),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile.adaptive(
                            key: const Key('hub_god_mode_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: Wrap(
                              spacing: 6.0,
                              runSpacing: 2.0,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text(
                                  'GOD MODE (COMBO LAB)',
                                  style: TextStyle(
                                    color: Color(0xFFFFD166),
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (isGodMode)
                                  const Text(
                                    '[LAB*]',
                                    style: TextStyle(
                                      color: Color(0xFFFFE58F),
                                      fontSize: 11.0,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: const Text(
                              'Session-only — progress not saved',
                              style: TextStyle(
                                color: Color(0xFFCBD5E1),
                                fontSize: 11.0,
                              ),
                            ),
                            value: isGodMode,
                            activeThumbColor: const Color(0xFFFFD166),
                            onChanged: (_) => sessionController.toggleGodMode(),
                          ),
                          const Divider(height: 1.0, color: Color(0xFF1E293B)),
                          SwitchListTile.adaptive(
                            key: const Key('hub_callouts_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'FLOATING COMBAT CALLOUTS',
                              style: TextStyle(
                                color: Color(0xFFE6F1FF),
                                fontSize: 12.0,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: const Text(
                              'Toggle crit damage numbers and reaction callout popups.',
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 10.5,
                              ),
                            ),
                            value: profile.showFloatingCallouts,
                            activeThumbColor: const Color(0xFF38BDF8),
                            onChanged:
                                sessionController.setShowFloatingCallouts,
                          ),
                          const Divider(height: 1.0, color: Color(0xFF1E293B)),
                          SwitchListTile.adaptive(
                            key: const Key('hub_sound_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'SOUND EFFECTS',
                              style: TextStyle(
                                color: Color(0xFFE6F1FF),
                                fontSize: 12.0,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: const Text(
                              'Procedural weapon, crit, reaction, and UI synth audio.',
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 10.5,
                              ),
                            ),
                            value: profile.soundEnabled,
                            activeThumbColor: const Color(0xFF34D399),
                            onChanged: sessionController.setSoundEnabled,
                          ),
                          const Divider(height: 1.0, color: Color(0xFF1E293B)),
                          SwitchListTile.adaptive(
                            key: const Key('hub_haptics_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'HAPTIC FEEDBACK',
                              style: TextStyle(
                                color: Color(0xFFE6F1FF),
                                fontSize: 12.0,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: const Text(
                              'Tactile pulses on crits, ultimates, boss kills, and taps.',
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 10.5,
                              ),
                            ),
                            value: profile.hapticsEnabled,
                            activeThumbColor: const Color(0xFF34D399),
                            onChanged: sessionController.setHapticsEnabled,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (activeUpdater != null && updateState != null) ...[
                    const SizedBox(height: 12.0),
                    _AppUpdatesCard(
                      controller: activeUpdater,
                      updateState: updateState,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _openGoalTarget(BuildContext context, NextGoalSummary goal) {
    switch (goal.kind) {
      case NextGoalKind.weaponUnlock:
        _openUpgradesDrawer(context, initialTab: 2);
      case NextGoalKind.chipUnlock:
        _openUpgradesDrawer(context, initialTab: 1);
      case NextGoalKind.upgradeMilestone:
      case NextGoalKind.upgradeLevel:
        _openUpgradesDrawer(context, initialTab: 0);
      case NextGoalKind.codexMilestone:
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ComboCodexScreen(
              discoveredFusions: sessionController.profile.discoveredFusions,
              isGodMode: sessionController.isGodMode,
            ),
          ),
        );
    }
  }

  Future<void> _openUpgradesDrawer(
    BuildContext context, {
    int initialTab = 0,
  }) async {
    var activeTab = initialTab;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0A1328),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (sheetContext) {
        return FractionallySizedBox(
          heightFactor: 0.78,
          child: StatefulBuilder(
            builder: (context, setSheetState) {
              return AnimatedBuilder(
                animation: sessionController,
                builder: (context, _) {
                  final profile = sessionController.profile;
                  return SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(14.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'ARMORY & META UPGRADES',
                                  style: TextStyle(
                                    color: Color(0xFFE6F1FF),
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Text(
                                '${profile.scrap} SCRAP • ${profile.blueprints} BP',
                                style: const TextStyle(
                                  color: Color(0xFFFFD166),
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              IconButton(
                                onPressed: () =>
                                    Navigator.of(sheetContext).pop(),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6.0),
                          Row(
                            children: [
                              _TabPill(
                                buttonKey: const Key('drawer_tab_upgrades'),
                                label: 'UPGRADES',
                                selected: activeTab == 0,
                                onTap: () => setSheetState(() => activeTab = 0),
                              ),
                              const SizedBox(width: 6.0),
                              _TabPill(
                                buttonKey: const Key('drawer_tab_chips'),
                                label:
                                    'CHIPS (${profile.equippedChips.length}/3)',
                                selected: activeTab == 1,
                                onTap: () => setSheetState(() => activeTab = 1),
                              ),
                              const SizedBox(width: 6.0),
                              _TabPill(
                                buttonKey: const Key('drawer_tab_weapons'),
                                label:
                                    'WEAPONS (${profile.unlockedWeapons.length}/10)',
                                selected: activeTab == 2,
                                onTap: () => setSheetState(() => activeTab = 2),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10.0),
                          Expanded(
                            child: ListView(
                              children: [
                                if (activeTab == 0)
                                  for (final spec
                                      in MetaProgressionCatalog.allUpgrades)
                                    _UpgradeListTile(
                                      spec: spec,
                                      profile: profile,
                                      onPurchase: () => sessionController
                                          .purchaseUpgrade(spec.id),
                                    )
                                else if (activeTab == 1)
                                  for (final spec
                                      in MetaProgressionCatalog.allChips)
                                    _ChipListTile(
                                      spec: spec,
                                      profile: profile,
                                      onUnlock: () =>
                                          sessionController.unlockChip(spec.id),
                                      onToggleEquip: () => sessionController
                                          .toggleEquipChip(spec.id),
                                    )
                                else
                                  for (final def in WeaponCatalog.all)
                                    _WeaponUnlockTile(
                                      weaponId: def.id,
                                      profile: profile,
                                      onUnlock: () => sessionController
                                          .unlockWeapon(def.id),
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
            },
          ),
        );
      },
    );
  }
}

class _HubHeader extends StatelessWidget {
  const _HubHeader({required this.profile, required this.isGodMode});

  final PlayerProfile profile;
  final bool isGodMode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(
          color: isGodMode ? const Color(0xCCFFD166) : const Color(0x5538BDF8),
        ),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AEGIS HIVE',
                  style: TextStyle(
                    color: Color(0xFF9EE8FF),
                    fontSize: 19.0,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
                Text(
                  'Command Hub • Offline Fortress Defense',
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.0),
                ),
              ],
            ),
          ),
          _CurrencyChip(
            label: 'SCRAP',
            value: '${profile.scrap}',
            color: const Color(0xFFFFD166),
          ),
          const SizedBox(width: 6.0),
          _CurrencyChip(
            label: 'BP',
            value: '${profile.blueprints}',
            color: const Color(0xFF38BDF8),
          ),
        ],
      ),
    );
  }
}

class _CurrencyChip extends StatelessWidget {
  const _CurrencyChip({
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
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _StageSelectorCard extends StatelessWidget {
  const _StageSelectorCard({
    required this.profile,
    required this.selectedStage,
    required this.onSelectStage,
  });

  final PlayerProfile profile;
  final StageDefinition selectedStage;
  final ValueChanged<int> onSelectStage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(color: const Color(0x4438BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'SELECT SECTOR STAGE',
                  style: TextStyle(
                    color: Color(0xFF9EE8FF),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 6.0),
              Flexible(
                child: Text(
                  'UNLOCKED: ${profile.highestStageUnlocked} / ${StageCatalog.totalStages}',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8.0),
          SizedBox(
            height: 44.0,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: StageCatalog.totalStages,
              separatorBuilder: (_, _) => const SizedBox(width: 6.0),
              itemBuilder: (context, index) {
                final stage = StageCatalog.all[index];
                final unlocked =
                    stage.stageNumber <= profile.highestStageUnlocked;
                final selected = stage.stageNumber == profile.selectedStage;
                final cleared = profile.clearedStages.contains(
                  stage.stageNumber,
                );
                return OutlinedButton(
                  key: Key('hub_stage_${stage.stageNumber}'),
                  onPressed: unlocked
                      ? () => onSelectStage(stage.stageNumber)
                      : null,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: selected
                        ? const Color(0x3338BDF8)
                        : const Color(0xFF0E1B36),
                    foregroundColor: selected
                        ? const Color(0xFF9EE8FF)
                        : (unlocked
                              ? const Color(0xFFE6F1FF)
                              : const Color(0xFF475569)),
                    side: BorderSide(
                      color: selected
                          ? const Color(0xFF38BDF8)
                          : (cleared
                                ? const Color(0x8834D399)
                                : const Color(0x33475569)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10.0),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!unlocked)
                        const Padding(
                          padding: EdgeInsets.only(right: 4.0),
                          child: Icon(Icons.lock_outline_rounded, size: 13.0),
                        )
                      else if (cleared)
                        const Padding(
                          padding: EdgeInsets.only(right: 4.0),
                          child: Icon(
                            Icons.check_circle_rounded,
                            size: 13.0,
                            color: Color(0xFF34D399),
                          ),
                        ),
                      Text(
                        stage.sectorTag,
                        style: const TextStyle(
                          fontSize: 12.0,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10.0),
          Wrap(
            spacing: 8.0,
            runSpacing: 2.0,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                selectedStage.name,
                style: const TextStyle(
                  color: Color(0xFFE6F1FF),
                  fontSize: 15.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'HP ${selectedStage.hpMultiplier.toStringAsFixed(2)}x • Scrap ${selectedStage.scrapMultiplier.toStringAsFixed(2)}x',
                style: const TextStyle(
                  color: Color(0xFFFFD166),
                  fontSize: 11.0,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3.0),
          Text(
            selectedStage.tacticalNote,
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.0),
          ),
        ],
      ),
    );
  }
}

class _HubNavCard extends StatelessWidget {
  const _HubNavCard({
    required this.cardKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final Key cardKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xEE0A1328),
      borderRadius: BorderRadius.circular(12.0),
      child: InkWell(
        key: cardKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 11.0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12.0),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 17.0,
                backgroundColor: accent.withValues(alpha: 0.16),
                child: Icon(icon, color: accent, size: 18.0),
              ),
              const SizedBox(width: 12.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: accent,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: OutlinedButton(
        key: buttonKey,
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: selected
              ? const Color(0x3338BDF8)
              : const Color(0xFF0E1B36),
          foregroundColor: selected
              ? const Color(0xFF9EE8FF)
              : const Color(0xFF94A3B8),
          side: BorderSide(
            color: selected ? const Color(0xFF38BDF8) : const Color(0x33475569),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 8.0),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: const TextStyle(fontSize: 11.0, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}

class _UpgradeListTile extends StatelessWidget {
  const _UpgradeListTile({
    required this.spec,
    required this.profile,
    required this.onPurchase,
  });

  final PermanentUpgradeSpec spec;
  final PlayerProfile profile;
  final VoidCallback onPurchase;

  @override
  Widget build(BuildContext context) {
    final level = profile.upgradeLevel(spec.id);
    final nextCost = profile.nextUpgradeCost(spec.id);
    final affordable = profile.canAffordUpgrade(spec.id);
    final nextMilestone = spec.nextMilestoneAfter(level);
    final unlockedPerks = spec.milestones
        .where((m) => level >= m.requiredLevel)
        .toList(growable: false);
    final progress = nextCost == null || nextCost <= 0
        ? 1.0
        : (profile.scrap / nextCost).clamp(0.0, 1.0);

    return Card(
      color: const Color(0xFF101D3A),
      margin: const EdgeInsets.only(bottom: 8.0),
      child: ListTile(
        title: Text(
          '${spec.displayName} (Lv.$level/${spec.maxLevel})',
          style: const TextStyle(
            color: Color(0xFFE6F1FF),
            fontSize: 13.0,
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              spec.description,
              style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5),
            ),
            if (unlockedPerks.isNotEmpty) ...[
              const SizedBox(height: 3.0),
              Text(
                'ACTIVE PERKS: ${unlockedPerks.map((m) => m.name).join(' • ')}',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 10.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            if (nextMilestone != null) ...[
              const SizedBox(height: 3.0),
              Text(
                'NEXT PERK LV.${nextMilestone.requiredLevel}: ${nextMilestone.name} — ${nextMilestone.effectSummary}',
                style: TextStyle(
                  color: level + 1 == nextMilestone.requiredLevel
                      ? const Color(0xFFFFD166)
                      : const Color(0xFF9EE8FF),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (nextCost != null && !affordable) ...[
              const SizedBox(height: 5.0),
              ClipRRect(
                borderRadius: BorderRadius.circular(3.0),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3.5,
                  backgroundColor: const Color(0xFF1E293B),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF38BDF8),
                  ),
                ),
              ),
            ],
          ],
        ),
        trailing: nextCost == null
            ? const Text(
                'MAX',
                style: TextStyle(
                  color: Color(0xFF34D399),
                  fontWeight: FontWeight.w800,
                ),
              )
            : FilledButton(
                key: Key('upgrade_buy_${spec.id.name}'),
                onPressed: affordable ? onPurchase : null,
                child: Text('$nextCost'),
              ),
      ),
    );
  }
}

class _ChipListTile extends StatelessWidget {
  const _ChipListTile({
    required this.spec,
    required this.profile,
    required this.onUnlock,
    required this.onToggleEquip,
  });

  final ChipSpec spec;
  final PlayerProfile profile;
  final VoidCallback onUnlock;
  final VoidCallback onToggleEquip;

  @override
  Widget build(BuildContext context) {
    final unlocked = profile.unlockedChips.contains(spec.id);
    final equipped = profile.equippedChips.contains(spec.id);
    final affordable = profile.canAffordChip(spec.id);
    final progress = spec.scrapCost <= 0
        ? 1.0
        : (profile.scrap / spec.scrapCost).clamp(0.0, 1.0);

    return Card(
      color: const Color(0xFF101D3A),
      margin: const EdgeInsets.only(bottom: 8.0),
      child: ListTile(
        title: Text(
          spec.displayName,
          style: const TextStyle(
            color: Color(0xFFE6F1FF),
            fontSize: 13.0,
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              spec.description,
              style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5),
            ),
            if (!unlocked && !affordable) ...[
              const SizedBox(height: 5.0),
              ClipRRect(
                borderRadius: BorderRadius.circular(3.0),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3.5,
                  backgroundColor: const Color(0xFF1E293B),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF34D399),
                  ),
                ),
              ),
            ],
          ],
        ),
        trailing: unlocked
            ? OutlinedButton(
                key: Key('chip_action_${spec.id.name}'),
                onPressed: onToggleEquip,
                child: Text(equipped ? 'EQUIPPED' : 'EQUIP'),
              )
            : FilledButton(
                key: Key('chip_action_${spec.id.name}'),
                onPressed: affordable ? onUnlock : null,
                child: Text('${spec.scrapCost}'),
              ),
      ),
    );
  }
}

class _WeaponUnlockTile extends StatelessWidget {
  const _WeaponUnlockTile({
    required this.weaponId,
    required this.profile,
    required this.onUnlock,
  });

  final WeaponId weaponId;
  final PlayerProfile profile;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final def = WeaponCatalog.definitionFor(weaponId);
    final unlocked = profile.unlockedWeapons.contains(def.id);
    final affordable = profile.canUnlockWeapon(def.id);
    final progress =
        (profile.blueprints / MetaProgressionCatalog.weaponUnlockBlueprintCost)
            .clamp(0.0, 1.0);

    return Card(
      color: const Color(0xFF101D3A),
      margin: const EdgeInsets.only(bottom: 8.0),
      child: ListTile(
        title: Text(
          '${def.displayName} (${def.element.displayName})',
          style: const TextStyle(
            color: Color(0xFFE6F1FF),
            fontSize: 13.0,
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              def.description,
              style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5),
            ),
            if (!unlocked && !affordable) ...[
              const SizedBox(height: 5.0),
              ClipRRect(
                borderRadius: BorderRadius.circular(3.0),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3.5,
                  backgroundColor: const Color(0xFF1E293B),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFFFFD166),
                  ),
                ),
              ),
            ],
          ],
        ),
        trailing: unlocked
            ? const Text(
                'UNLOCKED',
                style: TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 11.0,
                  fontWeight: FontWeight.w800,
                ),
              )
            : FilledButton(
                key: Key('weapon_unlock_${def.id.name}'),
                onPressed: affordable ? onUnlock : null,
                child: const Text(
                  '${MetaProgressionCatalog.weaponUnlockBlueprintCost} BP',
                ),
              ),
      ),
    );
  }
}

class _HubNextGoalBannerCard extends StatelessWidget {
  const _HubNextGoalBannerCard({required this.goal, required this.onTap});

  final NextGoalSummary goal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = goal.isReady
        ? const Color(0xFFFFD166)
        : const Color(0xFF38BDF8);
    return Material(
      key: const Key('hub_next_goal_card'),
      color: goal.isReady ? const Color(0xEE1E1809) : const Color(0xEE0A1328),
      borderRadius: BorderRadius.circular(12.0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 9.0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12.0),
            border: Border.all(
              color: accent.withValues(alpha: goal.isReady ? 0.9 : 0.55),
              width: goal.isReady ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    goal.isReady
                        ? Icons.auto_awesome_rounded
                        : Icons.flag_rounded,
                    size: 14.0,
                    color: accent,
                  ),
                  const SizedBox(width: 6.0),
                  Expanded(
                    child: Text(
                      goal.isReady
                          ? 'READY: ${goal.title.toUpperCase()}'
                          : 'NEXT UNLOCK: ${goal.title.toUpperCase()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: accent,
                        fontSize: 11.0,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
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
                  const SizedBox(width: 2.0),
                  Icon(Icons.chevron_right_rounded, size: 16.0, color: accent),
                ],
              ),
              const SizedBox(height: 5.0),
              ClipRRect(
                borderRadius: BorderRadius.circular(4.0),
                child: LinearProgressIndicator(
                  value: goal.progress,
                  minHeight: 4.5,
                  backgroundColor: const Color(0xFF1E293B),
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                ),
              ),
              const SizedBox(height: 4.0),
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
        ),
      ),
    );
  }
}

class _StorageWarningCard extends StatelessWidget {
  const _StorageWarningCard({required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('hub_storage_warning'),
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: const Color(0xFF231B0B),
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(color: const Color(0xAAFFD166), width: 1.1),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 18.0,
            color: Color(0xFFFFD166),
          ),
          const SizedBox(width: 8.0),
          const Expanded(
            child: Text(
              'Offline storage unavailable — changes remain in memory this session.',
              style: TextStyle(
                color: Color(0xFFFDE68A),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss storage notice',
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
            icon: const Icon(
              Icons.close_rounded,
              size: 16.0,
              color: Color(0xFFFFD166),
            ),
          ),
        ],
      ),
    );
  }
}

class _AcademyHighlightCard extends StatelessWidget {
  const _AcademyHighlightCard({
    required this.completedCount,
    required this.onStartT1,
    required this.onOpenGuide,
    required this.onDismiss,
  });

  final int completedCount;
  final VoidCallback onStartT1;
  final VoidCallback onOpenGuide;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('hub_tutorial_banner'),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0B1E26),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0xBB34D399), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.school_rounded,
                size: 18.0,
                color: Color(0xFF34D399),
              ),
              const SizedBox(width: 6.0),
              Expanded(
                child: Text(
                  'NEW COMMANDER ACADEMY ($completedCount/3 DRILLS)',
                  style: const TextStyle(
                    color: Color(0xFF34D399),
                    fontSize: 12.0,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              IconButton(
                key: const Key('hub_dismiss_tutorial_btn'),
                tooltip: 'Dismiss academy banner',
                visualDensity: VisualDensity.compact,
                onPressed: onDismiss,
                icon: const Icon(
                  Icons.close,
                  size: 16.0,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3.0),
          const Text(
            'Learn all 10 weapons, Element Reactions, Pairwise Fusions, Enemy classes & Wave controls in 3 short playable stages.',
            style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5),
          ),
          const SizedBox(height: 8.0),
          Wrap(
            spacing: 8.0,
            runSpacing: 6.0,
            children: [
              FilledButton(
                key: const Key('hub_start_tutorial_btn'),
                onPressed: onStartT1,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF34D399),
                  foregroundColor: const Color(0xFF050814),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'START T-1 DRILL',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                ),
              ),
              OutlinedButton(
                key: const Key('hub_open_guide_btn'),
                onPressed: onOpenGuide,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF9EE8FF),
                  side: const BorderSide(color: Color(0x7738BDF8)),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'OPEN FIELD GUIDE',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HubSwarmControlCard extends StatelessWidget {
  const _HubSwarmControlCard({
    required this.stageNumber,
    required this.swarmConfig,
    required this.onSelectDensity,
    required this.onOpenAdvanced,
  });

  final int stageNumber;
  final SwarmWaveConfig swarmConfig;
  final ValueChanged<double> onSelectDensity;
  final VoidCallback onOpenAdvanced;

  @override
  Widget build(BuildContext context) {
    final estTotal = StageWaveCatalog.estimateTotalEnemies(
      stageNumber: stageNumber,
      swarmConfig: swarmConfig,
    );
    const presets = <({String keyId, String label, double density})>[
      (keyId: '50', label: '0.5x', density: 0.5),
      (keyId: '100', label: '1.0x', density: 1.0),
      (keyId: '150', label: '1.5x', density: 1.5),
      (keyId: '200', label: '2.0x', density: 2.0),
      (keyId: '300', label: '3.0x', density: 3.0),
    ];

    return Container(
      key: const Key('hub_swarm_control_card'),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0x5538BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8.0,
            runSpacing: 4.0,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'SWARM & WAVE CONTROL',
                style: TextStyle(
                  color: Color(0xFF9EE8FF),
                  fontSize: 12.0,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              Text(
                '~$estTotal foes • Cap ${swarmConfig.maxSimultaneousEnemies}',
                style: const TextStyle(
                  color: Color(0xFFFFD166),
                  fontSize: 11.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8.0),
          Wrap(
            spacing: 6.0,
            runSpacing: 6.0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final p in presets)
                ChoiceChip(
                  key: Key('hub_swarm_chip_${p.keyId}'),
                  label: Text(
                    p.label,
                    style: const TextStyle(
                      fontSize: 11.0,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  selected:
                      (swarmConfig.swarmDensityMultiplier - p.density).abs() <
                      0.05,
                  selectedColor: const Color(0xFF38BDF8),
                  backgroundColor: const Color(0xFF0E1B36),
                  labelStyle: TextStyle(
                    color:
                        (swarmConfig.swarmDensityMultiplier - p.density).abs() <
                            0.05
                        ? const Color(0xFF050814)
                        : const Color(0xFFE2E8F0),
                  ),
                  side: const BorderSide(color: Color(0x5538BDF8)),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onSelectDensity(p.density),
                ),
              TextButton(
                onPressed: onOpenAdvanced,
                child: const Text(
                  'Tune Sliders >',
                  style: TextStyle(
                    color: Color(0xFF9EE8FF),
                    fontSize: 11.0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AppUpdateBannerCard extends StatelessWidget {
  const _AppUpdateBannerCard({
    required this.controller,
    required this.updateState,
  });

  final AppUpdateController controller;
  final AppUpdateState updateState;

  @override
  Widget build(BuildContext context) {
    final release = updateState.availableRelease!;
    final isError = updateState.stage == AppUpdateStage.error;
    final accent = isError ? const Color(0xFFFB7185) : const Color(0xFF38BDF8);
    final showProgress =
        updateState.stage == AppUpdateStage.downloading ||
        updateState.stage == AppUpdateStage.verifying;

    return Container(
      key: const Key('hub_update_banner'),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: isError ? const Color(0xEE240C16) : const Color(0xEE081B2C),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: accent, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.system_update_alt_rounded,
                size: 18.0,
                color: accent,
              ),
              const SizedBox(width: 6.0),
              Expanded(
                child: Text(
                  'UPDATE AVAILABLE • v${release.version.normalized}',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12.0,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              IconButton(
                key: const Key('hub_update_dismiss_btn'),
                tooltip: 'Dismiss update banner',
                visualDensity: VisualDensity.compact,
                onPressed: updateState.isBusy ? null : controller.dismissBanner,
                icon: const Icon(
                  Icons.close,
                  size: 16.0,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
          if (release.releaseNotes.isNotEmpty) ...[
            const SizedBox(height: 3.0),
            Text(
              release.releaseNotes,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5),
            ),
          ],
          if (updateState.statusMessage != null) ...[
            const SizedBox(height: 4.0),
            Text(
              updateState.statusMessage!,
              style: TextStyle(
                color: isError
                    ? const Color(0xFFFCA5A5)
                    : const Color(0xFF9EE8FF),
                fontSize: 11.0,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (showProgress) ...[
            const SizedBox(height: 8.0),
            LinearProgressIndicator(
              value: updateState.stage == AppUpdateStage.downloading
                  ? updateState.downloadProgress
                  : null,
              minHeight: 6.0,
              backgroundColor: const Color(0xFF1E293B),
              color: const Color(0xFF38BDF8),
              borderRadius: BorderRadius.circular(4.0),
            ),
          ],
          const SizedBox(height: 8.0),
          Wrap(
            spacing: 8.0,
            runSpacing: 6.0,
            children: _buildActions(updateState.stage),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildActions(AppUpdateStage stage) {
    switch (stage) {
      case AppUpdateStage.available:
        return [
          FilledButton(
            key: const Key('hub_update_download_btn'),
            onPressed: controller.downloadAndInstallUpdate,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF38BDF8),
              foregroundColor: const Color(0xFF050814),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'UPDATE NOW',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
            ),
          ),
        ];
      case AppUpdateStage.permissionRequired:
        return [
          FilledButton(
            key: const Key('hub_update_settings_btn'),
            onPressed: controller.openInstallPermissionSettings,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFFD166),
              foregroundColor: const Color(0xFF050814),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'ALLOW IN SETTINGS',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
            ),
          ),
          OutlinedButton(
            key: const Key('hub_update_install_btn'),
            onPressed: controller.triggerInstall,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF9EE8FF),
              side: const BorderSide(color: Color(0x7738BDF8)),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'INSTALL APK',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
          ),
        ];
      case AppUpdateStage.readyToInstall:
        return [
          FilledButton(
            key: const Key('hub_update_install_btn'),
            onPressed: controller.triggerInstall,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF34D399),
              foregroundColor: const Color(0xFF050814),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'INSTALL APK',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
            ),
          ),
        ];
      case AppUpdateStage.error:
        return [
          FilledButton(
            key: const Key('hub_update_retry_btn'),
            onPressed: controller.downloadAndInstallUpdate,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFB7185),
              foregroundColor: const Color(0xFF050814),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'RETRY UPDATE',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
            ),
          ),
        ];
      case AppUpdateStage.idle:
      case AppUpdateStage.checking:
      case AppUpdateStage.upToDate:
      case AppUpdateStage.downloading:
      case AppUpdateStage.verifying:
      case AppUpdateStage.installing:
        return const <Widget>[];
    }
  }
}

class _AppUpdatesCard extends StatelessWidget {
  const _AppUpdatesCard({required this.controller, required this.updateState});

  final AppUpdateController controller;
  final AppUpdateState updateState;

  @override
  Widget build(BuildContext context) {
    final versionLabel =
        updateState.currentVersion?.normalized ??
        controller.fallbackCurrentVersion;
    final hasHiddenUpdate =
        updateState.availableRelease != null && updateState.isBannerDismissed;
    final statusText =
        updateState.statusMessage ??
        (updateState.isSelfUpdateEnabled
            ? 'Direct GitHub Releases updater (no Play Store or Obtainium needed).'
            : 'Self-updater disabled in this build.');

    return Container(
      key: const Key('hub_updates_card'),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0x4438BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8.0,
            runSpacing: 6.0,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'APP VERSION v$versionLabel • DIRECT APK',
                style: const TextStyle(
                  color: Color(0xFF9EE8FF),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
              if (updateState.isSelfUpdateEnabled)
                OutlinedButton(
                  key: const Key('hub_check_updates_btn'),
                  onPressed: updateState.isBusy
                      ? null
                      : (hasHiddenUpdate
                            ? controller.unhideBanner
                            : () => controller.checkForUpdates(silent: false)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF9EE8FF),
                    side: const BorderSide(color: Color(0x6638BDF8)),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    updateState.stage == AppUpdateStage.checking
                        ? 'CHECKING...'
                        : (updateState.isBusy
                              ? 'UPDATING...'
                              : (hasHiddenUpdate
                                    ? 'OPEN UPDATE'
                                    : 'CHECK FOR UPDATES')),
                    style: const TextStyle(
                      fontSize: 11.0,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6.0),
          Text(
            statusText,
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.0),
          ),
        ],
      ),
    );
  }
}
