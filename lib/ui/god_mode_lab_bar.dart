import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/hive/hive_evolution_engine.dart';
import '../domain/hive/mutations.dart';
import '../domain/synergy/fusion_matrix.dart';
import '../domain/weapons/weapon_catalog.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';

/// Collapsible in-combat Combo Lab toolbar visible exclusively in God Mode.
class GodModeLabBar extends StatefulWidget {
  /// Creates a [GodModeLabBar] bound to [game].
  const GodModeLabBar({super.key, required this.game});

  /// Active Flame game running inside a God Mode session.
  final AegisHiveGame game;

  @override
  State<GodModeLabBar> createState() => _GodModeLabBarState();
}

class _GodModeLabBarState extends State<GodModeLabBar> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    if (!widget.game.isGodModeSession) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
      decoration: BoxDecoration(
        color: const Color(0xDD1F1707),
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(color: const Color(0xAAFFD166), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('lab_btn_collapse'),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              children: [
                const Icon(
                  Icons.science_rounded,
                  size: 14.0,
                  color: Color(0xFFFFD166),
                ),
                const SizedBox(width: 5.0),
                const Expanded(
                  child: Text(
                    'COMBO LAB • SESSION-ONLY SANDBOX',
                    style: TextStyle(
                      color: Color(0xFFFFE58F),
                      fontSize: 10.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 16.0,
                  color: const Color(0xFFFFD166),
                ),
              ],
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 5.0),
            Row(
              children: [
                Expanded(
                  child: _LabActionButton(
                    buttonKey: const Key('lab_btn_fusion'),
                    label: '+FUSION',
                    accent: const Color(0xFFFFD166),
                    onPressed: () => _openFusionPicker(context),
                  ),
                ),
                const SizedBox(width: 6.0),
                Expanded(
                  child: _LabActionButton(
                    buttonKey: const Key('lab_btn_mutate'),
                    label: '+MUTATE',
                    accent: const Color(0xFFFB7185),
                    onPressed: () => _openMutationDrawer(context),
                  ),
                ),
                const SizedBox(width: 6.0),
                Expanded(
                  flex: 2,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: widget.game.godShieldNotifier,
                    builder: (context, godShield, _) {
                      return _LabActionButton(
                        buttonKey: const Key('lab_btn_god_shield'),
                        label: godShield ? 'GOD-SHIELD: ON' : 'GOD-SHIELD: OFF',
                        accent: godShield
                            ? const Color(0xFF34D399)
                            : const Color(0xFF94A3B8),
                        filled: godShield,
                        onPressed: widget.game.toggleGodShield,
                      );
                    },
                  ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(width: 6.0),
                  ValueListenableBuilder<bool>(
                    valueListenable: widget.game.showDevPerfOverlay,
                    builder: (context, perfOn, _) {
                      return _LabActionButton(
                        buttonKey: const Key('lab_btn_perf'),
                        label: 'DBG',
                        accent: perfOn
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF94A3B8),
                        filled: perfOn,
                        onPressed: widget.game.toggleDevPerfOverlay,
                      );
                    },
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openFusionPicker(BuildContext context) async {
    var weaponA = WeaponId.aeroShotgun;
    var weaponB = WeaponId.flamewheel;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final pairSpec = FusionCatalog.pairFor(weaponA, weaponB);
            return AlertDialog(
              backgroundColor: const Color(0xFF0A1328),
              title: const Text(
                'INSTANT PAIR FUSION',
                style: TextStyle(
                  color: Color(0xFFFFD166),
                  fontSize: 15.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
              content: SizedBox(
                width: 340.0,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'WEAPON A',
                        style: TextStyle(
                          color: Color(0xFF9EE8FF),
                          fontSize: 11.0,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6.0),
                      Wrap(
                        spacing: 6.0,
                        runSpacing: 6.0,
                        children: WeaponCatalog.all
                            .map((def) {
                              final selected = def.id == weaponA;
                              return ChoiceChip(
                                key: Key('lab_fuse_a_${def.id.name}'),
                                label: Text(
                                  def.shortCode,
                                  style: const TextStyle(fontSize: 11.0),
                                ),
                                selected: selected,
                                onSelected: (_) {
                                  if (def.id == weaponB) {
                                    setDialogState(() {
                                      weaponB = weaponA;
                                      weaponA = def.id;
                                    });
                                  } else {
                                    setDialogState(() => weaponA = def.id);
                                  }
                                },
                              );
                            })
                            .toList(growable: false),
                      ),
                      const SizedBox(height: 12.0),
                      const Text(
                        'WEAPON B',
                        style: TextStyle(
                          color: Color(0xFF34D399),
                          fontSize: 11.0,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6.0),
                      Wrap(
                        spacing: 6.0,
                        runSpacing: 6.0,
                        children: WeaponCatalog.all
                            .map((def) {
                              final selected = def.id == weaponB;
                              return ChoiceChip(
                                key: Key('lab_fuse_b_${def.id.name}'),
                                label: Text(
                                  def.shortCode,
                                  style: const TextStyle(fontSize: 11.0),
                                ),
                                selected: selected,
                                onSelected: def.id == weaponA
                                    ? null
                                    : (_) => setDialogState(
                                        () => weaponB = def.id,
                                      ),
                              );
                            })
                            .toList(growable: false),
                      ),
                      const SizedBox(height: 12.0),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8.0),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1438),
                          borderRadius: BorderRadius.circular(8.0),
                          border: Border.all(color: const Color(0x88FFD166)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pairSpec.pairName,
                              style: const TextStyle(
                                color: Color(0xFFFFD166),
                                fontSize: 13.0,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4.0),
                            Text(
                              pairSpec.summary,
                              style: const TextStyle(
                                color: Color(0xFFCBD5E1),
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('CANCEL'),
                ),
                FilledButton(
                  key: const Key('lab_confirm_fusion'),
                  onPressed: () {
                    widget.game.labEquipAndFusePair(weaponA, weaponB);
                    Navigator.of(dialogContext).pop();
                  },
                  child: const Text('ACTIVATE FUSION'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openMutationDrawer(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0A1328),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (sheetContext) {
        return ValueListenableBuilder<HiveScanState>(
          valueListenable: widget.game.hiveScanNotifier,
          builder: (context, scan, _) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'LIVE MUTATION SPAWNER',
                            style: TextStyle(
                              color: Color(0xFFFFD166),
                              fontSize: 14.0,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          child: const Text('DONE'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8.0),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'DAMAGE MUTATIONS (AXIS 1)',
                              style: TextStyle(
                                color: Color(0xFFFB7185),
                                fontSize: 11.0,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6.0),
                            Wrap(
                              spacing: 6.0,
                              runSpacing: 6.0,
                              children: MutationCatalog.allDamageMutations
                                  .map((spec) {
                                    final active = scan.activeDamageMutations
                                        .contains(spec.id);
                                    return FilterChip(
                                      key: Key('lab_dmg_${spec.id.name}'),
                                      label: Text(spec.displayName),
                                      selected: active,
                                      onSelected: (_) => widget.game
                                          .labToggleDamageMutation(spec.id),
                                    );
                                  })
                                  .toList(growable: false),
                            ),
                            const SizedBox(height: 12.0),
                            const Text(
                              'BEHAVIORAL MUTATIONS (AXIS 2)',
                              style: TextStyle(
                                color: Color(0xFFE879F9),
                                fontSize: 11.0,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6.0),
                            Wrap(
                              spacing: 6.0,
                              runSpacing: 6.0,
                              children: MutationCatalog.allBehavioralMutations
                                  .map((spec) {
                                    final active =
                                        scan.activeBehavioralMutation ==
                                        spec.id;
                                    return FilterChip(
                                      key: Key('lab_beh_${spec.id.name}'),
                                      label: Text(spec.displayName),
                                      selected: active,
                                      onSelected: (_) => widget.game
                                          .labToggleBehavioralMutation(spec.id),
                                    );
                                  })
                                  .toList(growable: false),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _LabActionButton extends StatelessWidget {
  const _LabActionButton({
    required this.buttonKey,
    required this.label,
    required this.accent,
    required this.onPressed,
    this.filled = false,
  });

  final Key buttonKey;
  final String label;
  final Color accent;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      key: buttonKey,
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: filled
            ? accent.withValues(alpha: 0.24)
            : const Color(0xCC0A1328),
        foregroundColor: accent,
        side: BorderSide(color: accent.withValues(alpha: 0.85)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(0, 28.0),
        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 4.0),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}
