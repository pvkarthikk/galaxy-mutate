import '../synergy/fusion_matrix.dart';
import '../synergy/fusion_models.dart';
import '../weapons/weapon_id.dart';

/// Single cell within the 10×10 interactive Combo Codex matrix.
class ComboCodexEntry {
  /// Creates a [ComboCodexEntry].
  const ComboCodexEntry({
    required this.rowWeapon,
    required this.colWeapon,
    required this.isDiagonal,
    required this.isDiscovered,
    this.pairSpec,
    this.directionalSpec,
  });

  /// Row weapon (`Trigger` weapon on non-diagonal cells).
  final WeaponId rowWeapon;

  /// Column weapon (`Payload` donor weapon on non-diagonal cells).
  final WeaponId colWeapon;

  /// Whether [rowWeapon] == [colWeapon] (`self` mirror diagonal).
  final bool isDiagonal;

  /// Whether the unordered fusion pair has been discovered.
  final bool isDiscovered;

  /// Full unordered pair spec when non-diagonal.
  final FusionPairSpec? pairSpec;

  /// Directional `rowWeapon -> colWeapon` Trigger × Payload rule when non-diagonal.
  final DirectionalFusionSpec? directionalSpec;
}

/// Pure view model backing the 10×10 interactive Combo Codex grid (45 pairs).
class ComboCodexView {
  /// Creates a [ComboCodexView] from [discoveredPairs].
  ComboCodexView({required Set<WeaponPairKey> discoveredPairs})
    : discoveredPairs = Set<WeaponPairKey>.unmodifiable(discoveredPairs);

  /// Total unique unordered fusion pairs across all 10 weapons.
  static const int totalPairs = 45;

  /// Persistent discovered pair keys.
  final Set<WeaponPairKey> discoveredPairs;

  /// Number of unique pairs discovered (`0..45`).
  int get discoveredCount => mathMinPairs(discoveredPairs.length);

  /// Discovery completion ratio in `[0.0, 1.0]`.
  double get completionRatio => (discoveredCount / totalPairs).clamp(0.0, 1.0);

  /// Returns the [ComboCodexEntry] at `[rowIndex, colIndex]` (`0..9`).
  ComboCodexEntry cellAt(int rowIndex, int colIndex) {
    final rowWeapon = WeaponId.values[rowIndex];
    final colWeapon = WeaponId.values[colIndex];
    if (rowWeapon == colWeapon) {
      return ComboCodexEntry(
        rowWeapon: rowWeapon,
        colWeapon: colWeapon,
        isDiagonal: true,
        isDiscovered: false,
      );
    }

    final key = WeaponPairKey(rowWeapon, colWeapon);
    return ComboCodexEntry(
      rowWeapon: rowWeapon,
      colWeapon: colWeapon,
      isDiagonal: false,
      isDiscovered: discoveredPairs.contains(key),
      pairSpec: FusionCatalog.pairFor(rowWeapon, colWeapon),
      directionalSpec: FusionCatalog.directionalFor(rowWeapon, colWeapon),
    );
  }

  /// Generates the full 10×10 grid of [ComboCodexEntry] cells.
  List<List<ComboCodexEntry>> buildGrid() {
    const count = 10;
    return List<List<ComboCodexEntry>>.unmodifiable(
      List<List<ComboCodexEntry>>.generate(
        count,
        (row) => List<ComboCodexEntry>.unmodifiable(
          List<ComboCodexEntry>.generate(count, (col) => cellAt(row, col)),
        ),
      ),
    );
  }

  static int mathMinPairs(int value) => value > totalPairs ? totalPairs : value;
}
