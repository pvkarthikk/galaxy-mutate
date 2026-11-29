import '../combat/enemy_archetype.dart';
import '../combat/wave_spec.dart';
import '../hive/hive_config.dart';
import '../hive/mutations.dart';
import '../weapons/weapon_id.dart';

/// Identifiers for the 3 interactive Commander Academy training stages.
enum TutorialLessonId {
  weaponsAndTargeting,
  reactionsAndFusions,
  enemiesAndMutations,
}

/// Interactive coach tip displayed inside the Combat Arena during a training run.
class TutorialCoachTip {
  /// Creates a [TutorialCoachTip].
  const TutorialCoachTip({
    required this.badge,
    required this.title,
    required this.body,
    required this.actionHint,
  });

  /// Short step pill shown on the banner header.
  final String badge;

  /// Concise topic heading.
  final String title;

  /// Tactical explanation tailored to new commanders.
  final String body;

  /// Concrete control cue prompting what to try next.
  final String actionHint;
}

/// Playable training stage teaching core mechanics, synergies, or Hive counters.
class TutorialStageSpec {
  /// Creates a [TutorialStageSpec].
  const TutorialStageSpec({
    required this.id,
    required this.lessonNumber,
    required this.code,
    required this.title,
    required this.subtitle,
    required this.objectiveSummary,
    required this.waves,
    required this.hiveConfig,
    required this.starterLoadout,
    required this.coachTips,
    this.preAppliedDamageMutation,
    this.completionScrapReward = 30,
  });

  /// Stable tutorial identifier.
  final TutorialLessonId id;

  /// 1-based lesson number (`1..3`).
  final int lessonNumber;

  /// Compact badge code (`'T-1'`..`'T-3'`).
  final String code;

  /// Display title shown in the Academy banner and Field Guide.
  final String title;

  /// One-line topic summary.
  final String subtitle;

  /// Win condition & learning focus summary.
  final String objectiveSummary;

  /// Short curated wave schedule (3 waves per training stage).
  final List<WaveSpec> waves;

  /// Hive evolution rules active during the lesson.
  final HiveConfig hiveConfig;

  /// Pre-mounted dome turrets (`T1..T4`) configured for this lesson.
  final Map<int, ({WeaponId weaponId, int level})> starterLoadout;

  /// Step-through interactive coach cards shown during combat.
  final List<TutorialCoachTip> coachTips;

  /// Optional pre-seeded Axis-1 Damage Mutation to demonstrate counterplay.
  final DamageMutationId? preAppliedDamageMutation;

  /// First-time Scrap bonus awarded when clearing this lesson.
  final int completionScrapReward;
}

/// Illustrated Field Guide profile describing one [EnemyArchetype].
class EnemyGuideEntry {
  /// Creates an [EnemyGuideEntry].
  const EnemyGuideEntry({
    required this.archetype,
    required this.roleSummary,
    required this.threatNote,
    required this.counterTip,
  });

  /// Enemy class documented.
  final EnemyArchetype archetype;

  /// Short combat role tag.
  final String roleSummary;

  /// Movement / hull / dome threat behavior.
  final String threatNote;

  /// Recommended weapon or priority response.
  final String counterTip;
}

/// Pure-Dart curriculum of interactive tutorial stages and Field Guide entries.
abstract final class TutorialCatalog {
  /// Ordered list of all 3 playable Commander Academy lessons.
  static const List<TutorialStageSpec> all = <TutorialStageSpec>[
    TutorialStageSpec(
      id: TutorialLessonId.weaponsAndTargeting,
      lessonNumber: 1,
      code: 'T-1',
      title: 'Weapons, Sockets & Wave Control',
      subtitle: 'Master Dome turrets, Force Focus, Ultimates & +Wave pacing.',
      objectiveSummary: 'Survive 3 fast drill waves using Aero-Shotgun + Flamewheel, try Force Focus tap-targeting, and send Wave 2 early with +W.',
      hiveConfig: HiveConfig.off(),
      starterLoadout: <int, ({WeaponId weaponId, int level})>{
        1: (weaponId: WeaponId.aeroShotgun, level: 1),
        2: (weaponId: WeaponId.flamewheel, level: 1),
      },
      waves: <WaveSpec>[
        WaveSpec(
          waveNumber: 1,
          hpMultiplier: 0.75,
          damageMultiplier: 0.65,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 4,
              spawnIntervalSeconds: 0.85,
              initialDelaySeconds: 0.2,
            ),
          ],
        ),
        WaveSpec(
          waveNumber: 2,
          hpMultiplier: 0.85,
          damageMultiplier: 0.70,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 4,
              spawnIntervalSeconds: 0.75,
              initialDelaySeconds: 0.2,
            ),
            SpawnGroup(
              archetype: EnemyArchetype.flanker,
              count: 2,
              spawnIntervalSeconds: 1.2,
              initialDelaySeconds: 0.9,
            ),
          ],
        ),
        WaveSpec(
          waveNumber: 3,
          hpMultiplier: 0.95,
          damageMultiplier: 0.75,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 5,
              spawnIntervalSeconds: 0.70,
              initialDelaySeconds: 0.2,
            ),
            SpawnGroup(
              archetype: EnemyArchetype.bruiser,
              count: 1,
              spawnIntervalSeconds: 1.5,
              initialDelaySeconds: 1.2,
            ),
          ],
        ),
      ],
      coachTips: <TutorialCoachTip>[
        TutorialCoachTip(
          badge: 'WEAPONS',
          title: 'Fortress Dome & 4 Turret Sockets',
          body: 'Your center Guardian auto-fires while 4 Dome Sockets (T1–T4) mount 10 distinct weapons across 5 elements: Kinetic, Thermal, Electric, Energy & Swarm.',
          actionHint:
              'Tap an empty Dome slot or level up to draft new weapons.',
        ),
        TutorialCoachTip(
          badge: 'AIM & ULT',
          title: 'Target Priority & Ultimates',
          body: 'Cycle TARGET (Nearest / High HP / Boss) in the bottom dock, or tap any enemy on screen to lock Force Focus. Fire OVERDRIVE for 2x attack speed.',
          actionHint:
              'Tap an enemy ship directly to focus fire on dangerous foes.',
        ),
        TutorialCoachTip(
          badge: 'SWARM +W',
          title: 'Control Wave Pacing On Demand',
          body: 'Want bigger swarms or faster XP? Tap +W in the top bar anytime to call the next wave early, or tune Swarm Density in Pause / Hive Config.',
          actionHint: 'Try tapping +W in the top bar to launch the next wave immediately.',
        ),
      ],
    ),
    TutorialStageSpec(
      id: TutorialLessonId.reactionsAndFusions,
      lessonNumber: 2,
      code: 'T-2',
      title: 'Reactions & Pairwise Fusions',
      subtitle: 'Chain 10 Element Reactions & trigger 45 Lv.2+ weapon Fusions.',
      objectiveSummary: 'Watch Fractured + Burning ignite Shrapnel Blast reactions while T1 (Lv.2) + T2 (Lv.2) arc glowing fusion rails across the dome.',
      hiveConfig: HiveConfig.off(),
      starterLoadout: <int, ({WeaponId weaponId, int level})>{
        1: (weaponId: WeaponId.aeroShotgun, level: 2),
        2: (weaponId: WeaponId.flamewheel, level: 2),
      },
      waves: <WaveSpec>[
        WaveSpec(
          waveNumber: 1,
          hpMultiplier: 0.90,
          damageMultiplier: 0.70,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 5,
              spawnIntervalSeconds: 0.70,
              initialDelaySeconds: 0.2,
            ),
          ],
        ),
        WaveSpec(
          waveNumber: 2,
          hpMultiplier: 1.00,
          damageMultiplier: 0.75,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 4,
              spawnIntervalSeconds: 0.65,
              initialDelaySeconds: 0.2,
            ),
            SpawnGroup(
              archetype: EnemyArchetype.bruiser,
              count: 2,
              spawnIntervalSeconds: 1.4,
              initialDelaySeconds: 0.8,
            ),
          ],
        ),
        WaveSpec(
          waveNumber: 3,
          hpMultiplier: 1.05,
          damageMultiplier: 0.80,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.flanker,
              count: 3,
              spawnIntervalSeconds: 0.85,
              initialDelaySeconds: 0.2,
            ),
            SpawnGroup(
              archetype: EnemyArchetype.bruiser,
              count: 2,
              spawnIntervalSeconds: 1.3,
              initialDelaySeconds: 1.0,
            ),
          ],
        ),
      ],
      coachTips: <TutorialCoachTip>[
        TutorialCoachTip(
          badge: 'LAYER 1',
          title: '10 Automatic Element Reactions',
          body: 'Every element applies a Status Tag (Burning, Shocked, Pulled, Marked, Fractured). Mixing any 2 elements on an enemy detonates an automatic AoE reaction!',
          actionHint:
              'Look for "SHRAPNEL BLAST" callouts when Kinetic meets Thermal.',
        ),
        TutorialCoachTip(
          badge: 'LAYER 2',
          title: 'Gold Fusion Cards at Lv.2+',
          body: 'When two equipped weapons reach Lv.2, they link! Weapon A\'s Trigger automatically launches a donated Mini-Payload from Weapon B (45 pairs / 90 combos).',
          actionHint: 'Notice the golden energy rail pulsing between T1 and T2 on your Dome.',
        ),
        TutorialCoachTip(
          badge: 'CODEX',
          title: 'Zero RNG, Infinite Synergy',
          body: 'Discovering any Fusion permanently logs it into your 10×10 Combo Codex. Open Pause → Combo Codex anytime to study every weapon\'s Trigger & Payload.',
          actionHint: 'Experiment with different weapon pairs across runs or in Combo Lab.',
        ),
      ],
    ),
    TutorialStageSpec(
      id: TutorialLessonId.enemiesAndMutations,
      lessonNumber: 3,
      code: 'T-3',
      title: 'Enemies & Hive Mutations',
      subtitle: 'Read Swarm archetypes, armor weaknesses & Anti-RNG counters.',
      objectiveSummary: 'Defeat a Mini-Boss under active Carapace Armor by exploiting its built-in Thermal weakness while Electric/Kinetic support cleans up.',
      hiveConfig: HiveConfig.mild(),
      preAppliedDamageMutation: DamageMutationId.carapaceArmor,
      starterLoadout: <int, ({WeaponId weaponId, int level})>{
        1: (weaponId: WeaponId.aeroShotgun, level: 2),
        2: (weaponId: WeaponId.flamewheel, level: 2),
        3: (weaponId: WeaponId.teslaCoil, level: 2),
      },
      waves: <WaveSpec>[
        WaveSpec(
          waveNumber: 1,
          hpMultiplier: 0.85,
          damageMultiplier: 0.70,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 4,
              spawnIntervalSeconds: 0.70,
              initialDelaySeconds: 0.2,
            ),
            SpawnGroup(
              archetype: EnemyArchetype.flanker,
              count: 2,
              spawnIntervalSeconds: 1.1,
              initialDelaySeconds: 0.8,
            ),
          ],
        ),
        WaveSpec(
          waveNumber: 2,
          hpMultiplier: 0.95,
          damageMultiplier: 0.75,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.bruiser,
              count: 2,
              spawnIntervalSeconds: 1.5,
              initialDelaySeconds: 0.3,
            ),
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 4,
              spawnIntervalSeconds: 0.65,
              initialDelaySeconds: 0.5,
            ),
          ],
        ),
        WaveSpec(
          waveNumber: 3,
          hpMultiplier: 0.85,
          damageMultiplier: 0.75,
          interWaveDelaySeconds: 1.5,
          groups: <SpawnGroup>[
            SpawnGroup(
              archetype: EnemyArchetype.swarmer,
              count: 4,
              spawnIntervalSeconds: 0.75,
              initialDelaySeconds: 0.2,
            ),
            SpawnGroup(
              archetype: EnemyArchetype.miniBoss,
              count: 1,
              spawnIntervalSeconds: 1.0,
              initialDelaySeconds: 1.2,
            ),
          ],
        ),
      ],
      coachTips: <TutorialCoachTip>[
        TutorialCoachTip(
          badge: 'HOSTILES',
          title: '5 Alien Archetypes & Boss Waves',
          body: 'Swarmers rush in packs, Flankers weave down side lanes, Bruisers soak heavy fire, Mini-Bosses drop Blueprints + Rerolls (W5/W10), and Stage Bosses guard W15.',
          actionHint: 'Watch the red Danger Line above your Dome—tap priority threats early.',
        ),
        TutorialCoachTip(
          badge: 'AXIS 1',
          title: 'Damage Mutations Have Weaknesses',
          body: 'Every Damage Mutation resists your dominant element—like Carapace Armor resisting Kinetic—but carries a built-in weakness (+Thermal bonus) and speed trade-off!',
          actionHint: 'Tap the red "Carapace Armor" pill in the top bar anytime to inspect counters.',
        ),
        TutorialCoachTip(
          badge: 'AXIS 2',
          title: 'Behavioral Adaptations & Anti-RNG',
          body: 'From Wave 8+, enemies adapt to playstyle (Void Blinkers, EMP Disruptors, Cloaked Stalkers, Acid Spitters). Slot 1 in every level-up Draft guarantees a counter!',
          actionHint: 'Use EMP Repair Ult to uncloak stealth foes and restore Dome Shield.',
        ),
      ],
    ),
  ];

  /// Concise tactical breakdown for every enemy class in the Field Guide.
  static const List<EnemyGuideEntry> enemyGuideEntries = <EnemyGuideEntry>[
    EnemyGuideEntry(
      archetype: EnemyArchetype.swarmer,
      roleSummary: 'Fast Pack Rusher',
      threatNote: 'Low HP, spawns in tight clusters to overwhelm shield regen.',
      counterTip: 'Aero-Shotgun pellets, Flamewheel blades, or AoE reactions.',
    ),
    EnemyGuideEntry(
      archetype: EnemyArchetype.flanker,
      roleSummary: 'Weaving Lane Interceptor',
      threatNote: 'High speed with sinusoidal side-lane dodging maneuvers.',
      counterTip: 'Homing Hive Pod wasps, Sky-Barrage, or Tesla arc chains.',
    ),
    EnemyGuideEntry(
      archetype: EnemyArchetype.bruiser,
      roleSummary: 'Heavy Armored Vanguard',
      threatNote: 'High HP & 18 dome damage; stalls frontline DPS if ignored.',
      counterTip:
          'Focus Beam ramp damage, Hyper-Railgun crits, or Burning DoT.',
    ),
    EnemyGuideEntry(
      archetype: EnemyArchetype.miniBoss,
      roleSummary: 'Wave 5 & 10 Elite Command',
      threatNote: '260+ base HP; drops +1 Reroll Card & +1 Weapon Blueprint.',
      counterTip: 'Lock Force Focus + pop Overdrive Pulse to burn down fast.',
    ),
    EnemyGuideEntry(
      archetype: EnemyArchetype.stageBoss,
      roleSummary: 'Wave 15 Hive Overlord',
      threatNote: 'Massive hull & 60 dome hit; clearing awards +2 Blueprints.',
      counterTip: 'Combine Lv.2+ Fusion links with mutation weakness elements.',
    ),
  ];

  /// Looks up the [TutorialStageSpec] for [id].
  static TutorialStageSpec specFor(TutorialLessonId id) {
    return all.firstWhere((spec) => spec.id == id);
  }
}
