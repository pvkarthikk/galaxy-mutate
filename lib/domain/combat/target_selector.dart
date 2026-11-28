import '../arena_constants.dart';
import 'enemy_archetype.dart';
import 'target_priority.dart';

/// Pure target snapshot evaluated by [TargetSelector].
class TargetCandidate {
  /// Creates an immutable targeting candidate.
  const TargetCandidate({
    required this.id,
    required this.x,
    required this.y,
    required this.hp,
    required this.maxHp,
    required this.archetype,
    this.isMutated = false,
    this.isTargetable = true,
  });

  /// Unique runtime identifier for the enemy instance.
  final String id;

  /// Horizontal logical arena position.
  final double x;

  /// Vertical logical arena position.
  final double y;

  /// Current hit points.
  final double hp;

  /// Maximum hit points.
  final double maxHp;

  /// Enemy archetype used for Boss priority ranking.
  final EnemyArchetype archetype;

  /// Whether this enemy currently carries any Hive mutation.
  final bool isMutated;

  /// Whether weapons are allowed to lock onto this candidate.
  final bool isTargetable;

  /// Signed radial distance to the Fortress Dome arc.
  double get distanceToDome => ArenaConstants.distanceToDomeArc(x, y);
}

/// Deterministic target selection logic honoring Force Focus and [TargetPriority].
abstract final class TargetSelector {
  /// Picks the highest-priority valid target from [candidates], or `null`.
  static TargetCandidate? selectTarget({
    required List<TargetCandidate> candidates,
    required TargetPriority priority,
    String? forcedTargetId,
  }) {
    final eligible = candidates
        .where((candidate) => candidate.isTargetable && candidate.hp > 0)
        .toList(growable: false);
    if (eligible.isEmpty) {
      return null;
    }

    if (forcedTargetId != null) {
      for (final candidate in eligible) {
        if (candidate.id == forcedTargetId) {
          return candidate;
        }
      }
    }

    var best = eligible.first;
    for (var i = 1; i < eligible.length; i++) {
      final candidate = eligible[i];
      if (_compareCandidates(candidate, best, priority) < 0) {
        best = candidate;
      }
    }
    return best;
  }

  static int _compareCandidates(
    TargetCandidate a,
    TargetCandidate b,
    TargetPriority priority,
  ) {
    final primary = switch (priority) {
      TargetPriority.nearest => a.distanceToDome.compareTo(b.distanceToDome),
      TargetPriority.boss => _bossRank(
        b.archetype,
      ).compareTo(_bossRank(a.archetype)),
      TargetPriority.mutated => (b.isMutated ? 1 : 0).compareTo(
        a.isMutated ? 1 : 0,
      ),
      TargetPriority.lowestHp => a.hp.compareTo(b.hp),
    };
    if (primary != 0) {
      return primary;
    }

    final distanceTieBreak = a.distanceToDome.compareTo(b.distanceToDome);
    if (distanceTieBreak != 0) {
      return distanceTieBreak;
    }

    final verticalTieBreak = b.y.compareTo(a.y);
    if (verticalTieBreak != 0) {
      return verticalTieBreak;
    }

    return a.id.compareTo(b.id);
  }

  static int _bossRank(EnemyArchetype archetype) {
    return switch (archetype) {
      EnemyArchetype.stageBoss => 2,
      EnemyArchetype.miniBoss => 1,
      _ => 0,
    };
  }
}
