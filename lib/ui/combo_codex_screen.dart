import 'package:material_ui/material_ui.dart';

import '../domain/progression/combo_codex.dart';
import '../domain/synergy/fusion_models.dart';
import '../domain/weapons/weapon_catalog.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';

/// Interactive 10×10 Combo Codex screen showing all 45 pairwise weapon fusions.
class ComboCodexScreen extends StatelessWidget {
  /// Creates a [ComboCodexScreen] from [discoveredFusions].
  const ComboCodexScreen({
    super.key,
    required this.discoveredFusions,
    this.isGodMode = false,
  });

  /// Discovered unordered fusion pair keys.
  final Set<WeaponPairKey> discoveredFusions;

  /// Whether opened during an ephemeral God Mode session.
  final bool isGodMode;

  @override
  Widget build(BuildContext context) {
    final codex = ComboCodexView(discoveredPairs: discoveredFusions);
    final grid = codex.buildGrid();

    return Scaffold(
      backgroundColor: AegisHiveGame.spaceBackgroundColor,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1328),
        foregroundColor: const Color(0xFFE6F1FF),
        title: Row(
          children: [
            const Text(
              'COMBO CODEX',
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
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14.0),
            child: Center(
              child: Text(
                '${codex.discoveredCount} / ${ComboCodexView.totalPairs}',
                style: const TextStyle(
                  color: Color(0xFFFFD166),
                  fontSize: 14.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CodexProgressBanner(codex: codex),
              const SizedBox(height: 8.0),
              Expanded(
                child: SingleChildScrollView(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const columns = 11;
                      final cellSize = ((constraints.maxWidth - 4.0) / columns)
                          .floorToDouble();
                      return Column(
                        children: [
                          _HeaderRow(cellSize: cellSize),
                          for (
                            var rowIdx = 0;
                            rowIdx < WeaponId.values.length;
                            rowIdx++
                          )
                            _MatrixRow(
                              cellSize: cellSize,
                              rowWeapon: WeaponId.values[rowIdx],
                              entries: grid[rowIdx],
                              onTapEntry: (entry) =>
                                  _showEntryDialog(context, entry),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEntryDialog(
    BuildContext context,
    ComboCodexEntry entry,
  ) async {
    if (entry.isDiagonal) {
      return;
    }
    final rowDef = WeaponCatalog.definitionFor(entry.rowWeapon);
    final colDef = WeaponCatalog.definitionFor(entry.colWeapon);
    final pair = entry.pairSpec!;
    final directional = entry.directionalSpec!;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        if (!entry.isDiscovered) {
          return AlertDialog(
            backgroundColor: const Color(0xFF0A1328),
            title: Text(
              '${rowDef.displayName} × ${colDef.displayName}',
              style: const TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 15.0,
                fontWeight: FontWeight.w800,
              ),
            ),
            content: const Text(
              'Locked Pair. Equip both weapons to Lv.2+ in combat and draft their Gold Fusion Card to unlock this Trigger × Payload combo.',
              style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13.0),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('CLOSE'),
              ),
            ],
          );
        }

        final reciprocal = pair.forward.triggerWeapon == entry.rowWeapon
            ? pair.reverse
            : pair.forward;

        return AlertDialog(
          backgroundColor: const Color(0xFF0A1328),
          title: Text(
            pair.pairName,
            style: const TextStyle(
              color: Color(0xFFFFD166),
              fontSize: 16.0,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${rowDef.displayName} × ${colDef.displayName}',
                style: const TextStyle(
                  color: Color(0xFF9EE8FF),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10.0),
              Text(
                'Trigger × Payload (${directional.name})',
                style: const TextStyle(
                  color: Color(0xFFFFD166),
                  fontSize: 12.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3.0),
              Text(
                directional.description,
                style: const TextStyle(
                  color: Color(0xFFE6F1FF),
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 8.0),
              Text(
                'Reciprocal (${reciprocal.name})',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 12.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3.0),
              Text(
                reciprocal.description,
                style: const TextStyle(
                  color: Color(0xFFCBD5E1),
                  fontSize: 12.0,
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
}

class _CodexProgressBanner extends StatelessWidget {
  const _CodexProgressBanner({required this.codex});

  final ComboCodexView codex;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1328),
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(color: const Color(0x44FFD166)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '10×10 TRIGGER × PAYLOAD MATRIX',
                  style: TextStyle(
                    color: Color(0xFFE6F1FF),
                    fontSize: 11.0,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              Text(
                '${codex.discoveredCount} / ${ComboCodexView.totalPairs} UNLOCKED',
                style: const TextStyle(
                  color: Color(0xFFFFD166),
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
              value: codex.completionRatio,
              minHeight: 5.0,
              backgroundColor: const Color(0xFF1E293B),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFFFFD166),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.cellSize});

  final double cellSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: cellSize,
          height: cellSize * 0.85,
          child: const Center(
            child: Text(
              '×',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontSize: 11.0,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        for (final weapon in WeaponId.values)
          _WeaponAxisHeader(
            weapon: weapon,
            size: cellSize,
            height: cellSize * 0.85,
          ),
      ],
    );
  }
}

class _MatrixRow extends StatelessWidget {
  const _MatrixRow({
    required this.cellSize,
    required this.rowWeapon,
    required this.entries,
    required this.onTapEntry,
  });

  final double cellSize;
  final WeaponId rowWeapon;
  final List<ComboCodexEntry> entries;
  final ValueChanged<ComboCodexEntry> onTapEntry;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _WeaponAxisHeader(weapon: rowWeapon, size: cellSize, height: cellSize),
        for (final entry in entries)
          _CodexCell(
            size: cellSize,
            entry: entry,
            onTap: () => onTapEntry(entry),
          ),
      ],
    );
  }
}

class _WeaponAxisHeader extends StatelessWidget {
  const _WeaponAxisHeader({
    required this.weapon,
    required this.size,
    required this.height,
  });

  final WeaponId weapon;
  final double size;
  final double height;

  @override
  Widget build(BuildContext context) {
    final def = WeaponCatalog.definitionFor(weapon);
    final accent = AegisHiveGame.colorForElement(def.element);
    return SizedBox(
      width: size,
      height: height,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            def.shortCode,
            style: TextStyle(
              color: accent,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _CodexCell extends StatelessWidget {
  const _CodexCell({
    required this.size,
    required this.entry,
    required this.onTap,
  });

  final double size;
  final ComboCodexEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (entry.isDiagonal) {
      return SizedBox(
        width: size,
        height: size,
        child: Padding(
          padding: const EdgeInsets.all(1.5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF0B1122),
              borderRadius: BorderRadius.circular(4.0),
            ),
          ),
        ),
      );
    }

    final rowColor = AegisHiveGame.colorForElement(
      WeaponCatalog.definitionFor(entry.rowWeapon).element,
    );
    final bgColor = entry.isDiscovered
        ? rowColor.withValues(alpha: 0.28)
        : const Color(0xFF101930);
    final borderColor = entry.isDiscovered
        ? const Color(0xFFFFD166)
        : const Color(0x44334155);

    return SizedBox(
      width: size,
      height: size,
      child: Padding(
        padding: const EdgeInsets.all(1.5),
        child: InkWell(
          key: Key(
            'codex_cell_${entry.rowWeapon.name}_${entry.colWeapon.name}',
          ),
          onTap: onTap,
          borderRadius: BorderRadius.circular(4.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(4.0),
              border: Border.all(
                color: borderColor,
                width: entry.isDiscovered ? 1.2 : 0.8,
              ),
            ),
            child: Center(
              child: Text(
                entry.isDiscovered ? '★' : '·',
                style: TextStyle(
                  color: entry.isDiscovered
                      ? const Color(0xFFFFD166)
                      : const Color(0xFF475569),
                  fontSize: entry.isDiscovered ? 11.0 : 12.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
