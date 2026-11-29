import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Immutable snapshot of development-only runtime engine & pool telemetry.
class PerformanceSnapshot {
  /// Creates a [PerformanceSnapshot].
  const PerformanceSnapshot({
    required this.fps,
    required this.avgFrameTimeMs,
    required this.peakFrameTimeMs,
    required this.activeEnemies,
    required this.activeProjectiles,
    required this.activeParticles,
    required this.activeCallouts,
    required this.projectilePoolHitRate,
    required this.particlePoolHitRate,
    required this.hitsPerSecond,
    required this.synergiesPerSecond,
    required this.recentChains,
    required this.mutationSummary,
  });

  /// Empty baseline snapshot.
  static const PerformanceSnapshot empty = PerformanceSnapshot(
    fps: 0.0,
    avgFrameTimeMs: 0.0,
    peakFrameTimeMs: 0.0,
    activeEnemies: 0,
    activeProjectiles: 0,
    activeParticles: 0,
    activeCallouts: 0,
    projectilePoolHitRate: 1.0,
    particlePoolHitRate: 1.0,
    hitsPerSecond: 0.0,
    synergiesPerSecond: 0.0,
    recentChains: <String>[],
    mutationSummary: '',
  );

  /// Rolling frames-per-second derived from simulated frame deltas.
  final double fps;

  /// Rolling mean frame delta in milliseconds.
  final double avgFrameTimeMs;

  /// Peak frame delta observed inside the current sampling window (ms).
  final double peakFrameTimeMs;

  /// Active enemies currently mounted in the arena.
  final int activeEnemies;

  /// Active checked-out projectiles.
  final int activeProjectiles;

  /// Active checked-out spark particles.
  final int activeParticles;

  /// Active checked-out floating callouts.
  final int activeCallouts;

  /// Projectile pool reuse rate in `[0.0, 1.0]`.
  final double projectilePoolHitRate;

  /// Particle pool reuse rate in `[0.0, 1.0]`.
  final double particlePoolHitRate;

  /// Rolling combat hit events per second.
  final double hitsPerSecond;

  /// Rolling Layer-1/Layer-2 synergy activations per second.
  final double synergiesPerSecond;

  /// Recent Layer-2 directional fusion trigger log.
  final List<String> recentChains;

  /// Compact summary of Hive mutation effectiveness metrics.
  final String mutationSummary;
}

/// Development-only combat & rendering instrumentation tracker.
///
/// When [isEnabled] is `false` (default in release builds), all recording calls
/// exit immediately and no [ValueNotifier] is allocated.
class PerformanceMonitor {
  /// Creates a [PerformanceMonitor], defaulting [enabled] to [kDebugMode].
  PerformanceMonitor({bool? enabled})
    : isEnabled = enabled ?? kDebugMode,
      notifier = (enabled ?? kDebugMode)
          ? ValueNotifier<PerformanceSnapshot>(PerformanceSnapshot.empty)
          : null;

  /// Whether metrics collection and UI publishing are active.
  final bool isEnabled;

  /// Reactive snapshot notifier allocated only when [isEnabled] is `true`.
  final ValueNotifier<PerformanceSnapshot>? notifier;

  final List<double> _frameDeltas = <double>[];
  double _windowElapsed = 0.0;
  int _windowHits = 0;
  int _windowSynergies = 0;
  double _peakWindowDt = 0.0;
  PerformanceSnapshot _latest = PerformanceSnapshot.empty;

  /// Latest captured [PerformanceSnapshot].
  PerformanceSnapshot get latest => _latest;

  /// Records a single combat hit event.
  void recordHit() {
    if (!isEnabled) {
      return;
    }
    _windowHits++;
  }

  /// Records a Layer-1 reaction or Layer-2 fusion activation.
  void recordSynergyActivation([int count = 1]) {
    if (!isEnabled || count <= 0) {
      return;
    }
    _windowSynergies += count;
  }

  /// Records frame [dt] and refreshes [notifier] every 0.25s window.
  void sampleFrame({
    required double dt,
    required int activeEnemies,
    required int activeProjectiles,
    required int activeParticles,
    required int activeCallouts,
    required double projectilePoolHitRate,
    required double particlePoolHitRate,
    required List<String> recentChains,
    required String mutationSummary,
  }) {
    if (!isEnabled || !dt.isFinite || dt <= 0) {
      return;
    }

    _frameDeltas.add(dt);
    if (_frameDeltas.length > 60) {
      _frameDeltas.removeAt(0);
    }
    _windowElapsed += dt;
    _peakWindowDt = math.max(_peakWindowDt, dt);

    if (_windowElapsed < 0.25) {
      return;
    }

    final avgDt =
        _frameDeltas.fold<double>(0.0, (a, b) => a + b) / _frameDeltas.length;
    final fps = avgDt > 1e-6 ? (1.0 / avgDt) : 0.0;
    final windowSecs = math.max(0.05, _windowElapsed);

    _latest = PerformanceSnapshot(
      fps: fps,
      avgFrameTimeMs: avgDt * 1000.0,
      peakFrameTimeMs: _peakWindowDt * 1000.0,
      activeEnemies: activeEnemies,
      activeProjectiles: activeProjectiles,
      activeParticles: activeParticles,
      activeCallouts: activeCallouts,
      projectilePoolHitRate: projectilePoolHitRate,
      particlePoolHitRate: particlePoolHitRate,
      hitsPerSecond: _windowHits / windowSecs,
      synergiesPerSecond: _windowSynergies / windowSecs,
      recentChains: recentChains,
      mutationSummary: mutationSummary,
    );
    notifier?.value = _latest;

    _windowElapsed = 0.0;
    _windowHits = 0;
    _windowSynergies = 0;
    _peakWindowDt = 0.0;
  }

  /// Resets rolling telemetry counters for a restarted run.
  void reset() {
    if (!isEnabled) {
      return;
    }
    _frameDeltas.clear();
    _windowElapsed = 0.0;
    _windowHits = 0;
    _windowSynergies = 0;
    _peakWindowDt = 0.0;
    _latest = PerformanceSnapshot.empty;
    notifier?.value = _latest;
  }

  /// Disposes [notifier] when the owning game is removed.
  void dispose() {
    notifier?.dispose();
  }
}
