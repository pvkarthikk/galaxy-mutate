import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/combat/element_type.dart';

/// Semantic procedural audio cue identifiers triggered by gameplay and UI events.
enum GameSfxKind {
  guardianFire,
  turretFireKinetic,
  turretFireThermal,
  turretFireElectric,
  turretFireEnergy,
  turretFireSwarm,
  hitTick,
  critHit,
  weaknessHit,
  resistedHit,
  enemyKill,
  bossKill,
  elementReaction,
  fusionTrigger,
  fusionUnlock,
  domeShieldHit,
  domeHullHit,
  domeBreach,
  overdriveUlt,
  orbitalUlt,
  levelUp,
  cardPick,
  turretUpgrade,
  focusLock,
  waveIncoming,
  uiClick,
  victory,
}

/// Tactile vibration weight levels mapped to platform haptics.
enum GameHapticKind { selection, light, medium, heavy }

/// Contract for triggering pitch-varied procedural SFX and tactile haptics.
abstract interface class GameFeedbackService {
  /// Whether procedural sound effects are currently active.
  bool get soundEnabled;
  set soundEnabled(bool value);

  /// Whether platform haptic vibrations are currently active.
  bool get hapticsEnabled;
  set hapticsEnabled(bool value);

  /// Triggers a sound cue with optional [pitchScale] and [volume] (`0.0..1.0`).
  void playSfx(
    GameSfxKind kind, {
    double pitchScale = 1.0,
    double volume = 1.0,
  });

  /// Triggers a tactile haptic pulse.
  void playHaptic(GameHapticKind kind);

  /// Releases any internal resources when the owning game is disposed.
  void dispose();
}

/// Helper mapping an [ElementType] to its procedural weapon firing SFX cue.
GameSfxKind turretFireSfxForElement(ElementType element) {
  return switch (element) {
    ElementType.kinetic => GameSfxKind.turretFireKinetic,
    ElementType.thermal => GameSfxKind.turretFireThermal,
    ElementType.electric => GameSfxKind.turretFireElectric,
    ElementType.energy => GameSfxKind.turretFireEnergy,
    ElementType.swarmControl => GameSfxKind.turretFireSwarm,
  };
}

/// Silent, allocation-free feedback implementation for headless tests or desktop.
class NoOpGameFeedbackService implements GameFeedbackService {
  /// Creates a [NoOpGameFeedbackService].
  NoOpGameFeedbackService({
    this.soundEnabled = true,
    this.hapticsEnabled = true,
  });

  @override
  bool soundEnabled;

  @override
  bool hapticsEnabled;

  @override
  void playSfx(
    GameSfxKind kind, {
    double pitchScale = 1.0,
    double volume = 1.0,
  }) {}

  @override
  void playHaptic(GameHapticKind kind) {}

  @override
  void dispose() {}
}

/// Platform feedback service bridging to Android's native procedural PCM synth
/// (`com.pvkarthikk.galaxy_mutate/sfx`) and Flutter's [HapticFeedback].
///
/// Includes per-cue throttling and subtle pitch randomization (`±7%`) so rapid
/// multi-hit combat stays punchy, musical, and never floods the audio mixer.
class PlatformGameFeedbackService implements GameFeedbackService {
  /// Creates a [PlatformGameFeedbackService].
  PlatformGameFeedbackService({
    MethodChannel? channel,
    this.soundEnabled = true,
    this.hapticsEnabled = true,
    int? randomSeed,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _random = math.Random(randomSeed);

  /// Platform channel handled by Android `MainActivity` & `ProceduralSfxPlayer`.
  static const String channelName = 'com.pvkarthikk.galaxy_mutate/sfx';

  final MethodChannel _channel;
  final math.Random _random;
  final Map<GameSfxKind, int> _lastSfxMicros = <GameSfxKind, int>{};
  int _lastHapticMicros = 0;

  @override
  bool soundEnabled;

  @override
  bool hapticsEnabled;

  bool _channelUnavailable = false;
  bool _isDisposed = false;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  @override
  void playSfx(
    GameSfxKind kind, {
    double pitchScale = 1.0,
    double volume = 1.0,
  }) {
    if (_isDisposed || !soundEnabled || _channelUnavailable || !_isAndroid) {
      return;
    }
    final nowMicros = DateTime.now().microsecondsSinceEpoch;
    final cooldownMs = _sfxCooldownMs(kind);
    final last = _lastSfxMicros[kind];
    if (last != null && (nowMicros - last) < cooldownMs * 1000) {
      return;
    }
    _lastSfxMicros[kind] = nowMicros;

    final jitter = _pitchJitterFor(kind);
    final randomizedPitch =
        (pitchScale * (1.0 + (_random.nextDouble() * 2.0 - 1.0) * jitter))
            .clamp(0.55, 1.85);
    final clampedVolume = volume.clamp(0.05, 1.0);

    unawaited(_invokePlay(kind.name, randomizedPitch, clampedVolume));
  }

  Future<void> _invokePlay(String id, double pitch, double volume) async {
    try {
      await _channel.invokeMethod<void>('play', <String, Object>{
        'id': id,
        'pitch': pitch,
        'volume': volume,
      });
    } on MissingPluginException {
      _channelUnavailable = true;
    } on PlatformException {
      // Ignore transient platform audio focus errors safely.
    }
  }

  @override
  void playHaptic(GameHapticKind kind) {
    if (_isDisposed || !hapticsEnabled || !_isAndroid) {
      return;
    }
    final nowMicros = DateTime.now().microsecondsSinceEpoch;
    final minGapMs = switch (kind) {
      GameHapticKind.selection => 30,
      GameHapticKind.light => 45,
      GameHapticKind.medium => 65,
      GameHapticKind.heavy => 80,
    };
    if ((nowMicros - _lastHapticMicros) < minGapMs * 1000) {
      return;
    }
    _lastHapticMicros = nowMicros;

    unawaited(_triggerPlatformHaptic(kind));
  }

  Future<void> _triggerPlatformHaptic(GameHapticKind kind) async {
    try {
      switch (kind) {
        case GameHapticKind.selection:
          await HapticFeedback.selectionClick();
        case GameHapticKind.light:
          await HapticFeedback.lightImpact();
        case GameHapticKind.medium:
          await HapticFeedback.mediumImpact();
        case GameHapticKind.heavy:
          await HapticFeedback.heavyImpact();
      }
    } on MissingPluginException {
      // Headless / unsupported platform.
    } on PlatformException {
      // Ignore OS haptic rejections.
    }
  }

  static int _sfxCooldownMs(GameSfxKind kind) {
    return switch (kind) {
      GameSfxKind.guardianFire => 70,
      GameSfxKind.turretFireKinetic ||
      GameSfxKind.turretFireThermal ||
      GameSfxKind.turretFireElectric ||
      GameSfxKind.turretFireEnergy ||
      GameSfxKind.turretFireSwarm => 65,
      GameSfxKind.hitTick => 55,
      GameSfxKind.resistedHit => 75,
      GameSfxKind.critHit => 45,
      GameSfxKind.weaknessHit => 50,
      GameSfxKind.enemyKill => 40,
      GameSfxKind.elementReaction => 85,
      GameSfxKind.fusionTrigger => 95,
      GameSfxKind.domeShieldHit || GameSfxKind.domeHullHit => 70,
      GameSfxKind.uiClick || GameSfxKind.focusLock => 30,
      GameSfxKind.bossKill ||
      GameSfxKind.fusionUnlock ||
      GameSfxKind.domeBreach ||
      GameSfxKind.overdriveUlt ||
      GameSfxKind.orbitalUlt ||
      GameSfxKind.levelUp ||
      GameSfxKind.cardPick ||
      GameSfxKind.turretUpgrade ||
      GameSfxKind.waveIncoming ||
      GameSfxKind.victory => 0,
    };
  }

  static double _pitchJitterFor(GameSfxKind kind) {
    return switch (kind) {
      GameSfxKind.guardianFire ||
      GameSfxKind.turretFireKinetic ||
      GameSfxKind.turretFireThermal ||
      GameSfxKind.turretFireElectric ||
      GameSfxKind.turretFireEnergy ||
      GameSfxKind.turretFireSwarm ||
      GameSfxKind.hitTick ||
      GameSfxKind.critHit ||
      GameSfxKind.weaknessHit ||
      GameSfxKind.resistedHit ||
      GameSfxKind.enemyKill => 0.075,
      GameSfxKind.elementReaction ||
      GameSfxKind.fusionTrigger ||
      GameSfxKind.domeShieldHit ||
      GameSfxKind.domeHullHit => 0.04,
      _ => 0.015,
    };
  }

  @override
  void dispose() {
    _isDisposed = true;
    _lastSfxMicros.clear();
  }
}
