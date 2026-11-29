import 'package:material_ui/material_ui.dart';

import '../data/session_controller.dart';
import '../domain/combat/enemy_archetype.dart';
import '../domain/hive/mutations.dart';
import '../domain/progression/combo_codex.dart';
import '../domain/progression/player_profile.dart';
import '../domain/synergy/element_reaction.dart';
import '../domain/synergy/fusion_matrix.dart';
import '../domain/tutorial/tutorial_catalog.dart';
import '../domain/weapons/weapon_catalog.dart';
import '../engine/aegis_hive_game.dart';
import 'combat_screen.dart';
import 'combo_codex_screen.dart';
import 'widgets/element_badge.dart';
import 'widgets/weapon_glyph.dart';

/// Illustrated interactive academy & Field Guide covering:
/// 1) Playable Training Stages (T-1..T-3)
/// 2) All 10 Weapons, elements, triggers & payloads
/// 3) Layer-1 Reactions & Layer-2 Fusions
/// 4) All 5 Enemy Archetypes & 2-Axis Hive Mutations
class FieldGuideScreen extends StatelessWidget {
  /// Creates a [FieldGuideScreen].
  const FieldGuideScreen({
    super.key,
    required this.sessionController,
    this.combatGameFactory,
    this.initialTabIndex = 0,
  });

  /// Coordinates player profile progress, completed lessons & sandbox isolation.
  final SessionController sessionController;

  /// Optional custom game factory passed through when starting a training run.
  final AegisHiveGame Function()? combatGameFactory;

  /// Initial tab (`0=Training, 1=Weapons, 2=Fusions, 3=Enemies`).
  final int initialTabIndex;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: sessionController,
      builder: (context, _) {
        final profile = sessionController.profile;
        return DefaultTabController(
          length: 4,
          initialIndex: initialTabIndex.clamp(0, 3),
          child: Scaffold(
            key: const Key('field_guide_screen'),
            backgroundColor: AegisHiveGame.spaceBackgroundColor,
            appBar: AppBar(
              backgroundColor: const Color(0xFF0A1328),
              foregroundColor: const Color(0xFF9EE8FF),
              title: const Text(
                'COMMANDER ACADEMY & FIELD GUIDE',
                style: TextStyle(
                  fontSize: 14.0,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.7,
                ),
              ),
              bottom: const TabBar(
                isScrollable: true,
                indicatorColor: Color(0xFF34D399),
                labelColor: Color(0xFF34D399),
                unselectedLabelColor: Color(0xFF94A3B8),
                tabs: [
                  Tab(key: Key('guide_tab_training'), text: 'TRAINING'),
                  Tab(key: Key('guide_tab_weapons'), text: 'WEAPONS'),
                  Tab(key: Key('guide_tab_fusions'), text: 'FUSIONS'),
                  Tab(key: Key('guide_tab_enemies'), text: 'ENEMIES'),
                ],
              ),
            ),
            body: SafeArea(
              child: TabBarView(
                children: [
                  _TrainingTab(
                    profile: profile,
                    onStartLesson: (lesson) {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => CombatScreen(
                            sessionController: sessionController,
                            tutorialStage: lesson,
                            gameFactory: combatGameFactory,
                          ),
                        ),
                      );
                    },
                  ),
                  const _WeaponsTab(),
                  _FusionsTab(
                    profile: profile,
                    onOpenCodex: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => ComboCodexScreen(
                            discoveredFusions: profile.discoveredFusions,
                            isGodMode: sessionController.isGodMode,
                          ),
                        ),
                      );
                    },
                  ),
                  const _EnemiesTab(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TrainingTab extends StatelessWidget {
  const _TrainingTab({required this.profile, required this.onStartLesson});

  final PlayerProfile profile;
  final ValueChanged<TutorialStageSpec> onStartLesson;

  @override
  Widget build(BuildContext context) {
    final completed = profile.completedTutorials;
    return ListView(
      padding: const EdgeInsets.all(14.0),
      children: [
        _GuideCalloutCard(
          title: 'COMMANDER DRILLS (${completed.length}/3 COMPLETED)',
          body: 'Complete the 3 short training stages to learn turret synergies, wave control (+W), and mutation counterplay. First clear grants +30 Scrap per drill.',
          accent: const Color(0xFF34D399),
        ),
        const SizedBox(height: 10.0),
        for (final spec in TutorialCatalog.all) ...[
          _TrainingLessonCard(
            spec: spec,
            isCleared: completed.contains(spec.id),
            onStart: () => onStartLesson(spec),
          ),
          const SizedBox(height: 10.0),
        ],
      ],
    );
  }
}

class _TrainingLessonCard extends StatelessWidget {
  const _TrainingLessonCard({
    required this.spec,
    required this.isCleared,
    required this.onStart,
  });

  final TutorialStageSpec spec;
  final bool isCleared;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final accent = isCleared
        ? const Color(0xFF34D399)
        : const Color(0xFF38BDF8);
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xEE0A1328),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: accent.withValues(alpha: 0.65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6.0,
            runSpacing: 4.0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _PillTag(label: spec.code, color: accent),
              Text(
                spec.title,
                style: const TextStyle(
                  color: Color(0xFFE6F1FF),
                  fontSize: 14.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (isCleared)
                const _PillTag(label: 'CLEARED', color: Color(0xFF34D399))
              else
                _PillTag(
                  label: '+${spec.completionScrapReward} SCRAP',
                  color: const Color(0xFFFFD166),
                ),
            ],
          ),
          const SizedBox(height: 4.0),
          Text(
            spec.subtitle,
            style: const TextStyle(
              color: Color(0xFF9EE8FF),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5.0),
          Text(
            spec.objectiveSummary,
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 11.5,
              height: 1.28,
            ),
          ),
          const SizedBox(height: 8.0),
          Wrap(
            spacing: 8.0,
            runSpacing: 6.0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final slot in spec.starterLoadout.values) ...[
                WeaponGlyph(
                  weaponId: slot.weaponId,
                  accentColor: AegisHiveGame.colorForElement(
                    WeaponCatalog.definitionFor(slot.weaponId).element,
                  ),
                  size: 20.0,
                ),
                Text(
                  '${WeaponCatalog.definitionFor(slot.weaponId).shortCode} Lv.${slot.level}',
                  style: const TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10.0),
          FilledButton(
            key: Key('guide_start_${spec.id.name}'),
            onPressed: onStart,
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: const Color(0xFF050814),
            ),
            child: Text(
              isCleared ? 'REPLAY ${spec.code}' : 'START ${spec.code}',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeaponsTab extends StatelessWidget {
  const _WeaponsTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14.0),
      children: [
        const _GuideCalloutCard(
          title: '10-WEAPON ARSENAL (5 ELEMENTS × 2 ARCHETYPES)',
          body: 'Each weapon applies an elemental Status Tag and brings a unique Trigger Event and Donated Mini-Payload when linked at Lv.2+.',
          accent: Color(0xFF38BDF8),
        ),
        const SizedBox(height: 10.0),
        for (final def in WeaponCatalog.all) ...[
          Builder(
            builder: (context) {
              final accent = AegisHiveGame.colorForElement(def.element);
              final synergy = FusionCatalog.profileFor(def.id);
              final lv1 = def.statsForLevel(1);
              final lv5 = def.statsForLevel(5);
              return Container(
                margin: const EdgeInsets.only(bottom: 10.0),
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: const Color(0xEE0A1328),
                  borderRadius: BorderRadius.circular(12.0),
                  border: Border.all(color: accent.withValues(alpha: 0.55)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8.0,
                      runSpacing: 4.0,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        WeaponGlyph(
                          weaponId: def.id,
                          accentColor: accent,
                          size: 26.0,
                        ),
                        Text(
                          '${def.displayName} [${def.shortCode}]',
                          style: const TextStyle(
                            color: Color(0xFFE6F1FF),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        ElementBadge(element: def.element, compact: true),
                        _PillTag(
                          label: def.statusTag.displayName.toUpperCase(),
                          color: accent,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6.0),
                    Text(
                      def.description,
                      style: const TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 5.0),
                    Text(
                      'Base Dmg: ${lv1.damage.round()} -> ${lv5.damage.round()} (Lv.1–Lv.5) • '
                      'Cooldown: ${lv1.fireIntervalSeconds.toStringAsFixed(2)}s -> ${lv5.fireIntervalSeconds.toStringAsFixed(2)}s',
                      style: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5.0),
                    Text(
                      'Fusion Trigger: ${synergy.triggerClause}\n'
                      'Donates Payload: ${synergy.payloadNoun} (${synergy.payloadClause})',
                      style: const TextStyle(
                        color: Color(0xFFFDE68A),
                        fontSize: 11.0,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _FusionsTab extends StatelessWidget {
  const _FusionsTab({required this.profile, required this.onOpenCodex});

  final PlayerProfile profile;
  final VoidCallback onOpenCodex;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14.0),
      children: [
        _GuideCalloutCard(
          title: '2-LAYER SYNERGY ENGINE',
          body:
              'Layer 1: Mixing any 2 elements on a foe detonates 1 of 10 automatic Reactions.\n'
              'Layer 2: Upgrading 2 different turrets to Lv.2+ unlocks their Gold Fusion Card—Trigger A fires Payload B and Trigger B fires Payload A (45 pairs / 90 combos).',
          accent: const Color(0xFFFFD166),
        ),
        const SizedBox(height: 8.0),
        OutlinedButton.icon(
          key: const Key('guide_open_codex_btn'),
          onPressed: onOpenCodex,
          icon: const Icon(Icons.grid_view_rounded, size: 18.0),
          label: Text(
            'OPEN 10×10 COMBO CODEX (${profile.discoveredFusions.length}/${ComboCodexView.totalPairs})',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFFFD166),
            side: const BorderSide(color: Color(0xAAFFD166)),
          ),
        ),
        const SizedBox(height: 12.0),
        const Text(
          'ALL 10 ELEMENT REACTIONS (LAYER 1)',
          style: TextStyle(
            color: Color(0xFF9EE8FF),
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 8.0),
        for (final r in ElementReactionCatalog.all)
          Container(
            margin: const EdgeInsets.only(bottom: 8.0),
            padding: const EdgeInsets.all(11.0),
            decoration: BoxDecoration(
              color: const Color(0xEE0A1328),
              borderRadius: BorderRadius.circular(11.0),
              border: Border.all(color: const Color(0x4438BDF8)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6.0,
                  runSpacing: 4.0,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ElementBadge(element: r.elementA, compact: true),
                    const Text(
                      '+',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    ElementBadge(element: r.elementB, compact: true),
                    Text(
                      r.displayName,
                      style: const TextStyle(
                        color: Color(0xFFFFE58F),
                        fontSize: 13.0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    _PillTag(
                      label: '+${(r.bonusDamageMultiplier * 100).round()}% DMG',
                      color: const Color(0xFF34D399),
                    ),
                  ],
                ),
                const SizedBox(height: 5.0),
                Text(
                  r.description,
                  style: const TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EnemiesTab extends StatelessWidget {
  const _EnemiesTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14.0),
      children: [
        const Text(
          'SWARM ARCHETYPES (5 CLASSES)',
          style: TextStyle(
            color: Color(0xFF9EE8FF),
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 8.0),
        for (final entry in TutorialCatalog.enemyGuideEntries) ...[
          Builder(
            builder: (context) {
              final stats = EnemyArchetypeCatalog.statsFor(entry.archetype);
              final accent = stats.isBoss
                  ? const Color(0xFFFFD166)
                  : const Color(0xFFFB7185);
              return Container(
                margin: const EdgeInsets.only(bottom: 8.0),
                padding: const EdgeInsets.all(11.0),
                decoration: BoxDecoration(
                  color: const Color(0xEE0A1328),
                  borderRadius: BorderRadius.circular(11.0),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 6.0,
                      runSpacing: 4.0,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          stats.displayName,
                          style: TextStyle(
                            color: accent,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        _PillTag(label: entry.roleSummary, color: accent),
                      ],
                    ),
                    const SizedBox(height: 4.0),
                    Text(
                      'Base HP ${stats.baseHp.round()} • Speed ${stats.moveSpeed.round()} • Dome Hit ${stats.domeDamage.round()}',
                      style: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4.0),
                    Text(
                      entry.threatNote,
                      style: const TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 3.0),
                    Text(
                      'Counter: ${entry.counterTip}',
                      style: const TextStyle(
                        color: Color(0xFF34D399),
                        fontSize: 11.0,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
        const SizedBox(height: 10.0),
        const Text(
          'AXIS 1: DAMAGE MUTATIONS (BUILT-IN WEAKNESSES)',
          style: TextStyle(
            color: Color(0xFFFDA4AF),
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 8.0),
        for (final mut in MutationCatalog.allDamageMutations)
          Container(
            margin: const EdgeInsets.only(bottom: 8.0),
            padding: const EdgeInsets.all(11.0),
            decoration: BoxDecoration(
              color: const Color(0xEE0A1328),
              borderRadius: BorderRadius.circular(11.0),
              border: Border.all(color: const Color(0x55FB7185)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  mut.displayName,
                  style: const TextStyle(
                    color: Color(0xFFFECDD3),
                    fontSize: 13.0,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5.0),
                Wrap(
                  spacing: 6.0,
                  runSpacing: 4.0,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Resists:',
                      style: TextStyle(
                        color: Color(0xFFFCA5A5),
                        fontSize: 11.0,
                      ),
                    ),
                    ElementBadge(element: mut.resistsElement, compact: true),
                    const Text(
                      'Weak to:',
                      style: TextStyle(
                        color: Color(0xFF34D399),
                        fontSize: 11.0,
                      ),
                    ),
                    ElementBadge(element: mut.weaknessElement, compact: true),
                  ],
                ),
                const SizedBox(height: 4.0),
                Text(
                  mut.tradeOffSummary,
                  style: const TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 11.0,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10.0),
        const Text(
          'AXIS 2: BEHAVIORAL MUTATIONS (WAVE 8+)',
          style: TextStyle(
            color: Color(0xFFF5D0FE),
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 8.0),
        for (final beh in MutationCatalog.allBehavioralMutations)
          Container(
            margin: const EdgeInsets.only(bottom: 8.0),
            padding: const EdgeInsets.all(11.0),
            decoration: BoxDecoration(
              color: const Color(0xEE0A1328),
              borderRadius: BorderRadius.circular(11.0),
              border: Border.all(color: const Color(0x55E879F9)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  beh.displayName,
                  style: const TextStyle(
                    color: Color(0xFFF5D0FE),
                    fontSize: 13.0,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3.0),
                Text(
                  'Trigger: ${beh.triggerConditionSummary}\n${beh.behaviorSummary}',
                  style: const TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 11.2,
                    height: 1.28,
                  ),
                ),
                const SizedBox(height: 4.0),
                Text(
                  'Counter: ${beh.counterSummary}',
                  style: const TextStyle(
                    color: Color(0xFF34D399),
                    fontSize: 11.0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _GuideCalloutCard extends StatelessWidget {
  const _GuideCalloutCard({
    required this.title,
    required this.body,
    required this.accent,
  });

  final String title;
  final String body;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              color: accent,
              fontSize: 12.0,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4.0),
          Text(
            body,
            style: const TextStyle(
              color: Color(0xFFE2E8F0),
              fontSize: 11.5,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _PillTag extends StatelessWidget {
  const _PillTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(5.0),
        border: Border.all(color: color.withValues(alpha: 0.75)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
