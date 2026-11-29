import '../combat/element_type.dart';
import '../weapons/weapon_id.dart';

/// 10 declarative Trigger Listeners (1 per weapon) for Layer-2 Fusions.
enum TriggerEventType {
  shotgunPelletBurst,
  railgunWallRicochet,
  flamewheelBounce,
  barrageMissileImpact,
  teslaChainJump,
  stormBoltStrike,
  prismBeamRefract,
  focusLockTick,
  hiveWaspStrike,
  gravityWellPulse,
}

/// 10 declarative Donated Mini-Payloads (1 per weapon) for Layer-2 Fusions.
enum MiniPayloadType {
  shrapnelBurst,
  miniRailSlug,
  emberSaw,
  microMissile,
  arcSpark,
  miniSkyBolt,
  splitLaserRay,
  searingPulse,
  seekerWasp,
  microVortex,
}

/// Declarative Trigger + Donated Mini-Payload capability for one weapon.
class WeaponSynergyProfile {
  /// Creates a [WeaponSynergyProfile].
  const WeaponSynergyProfile({
    required this.weaponId,
    required this.triggerType,
    required this.triggerPrefix,
    required this.triggerClause,
    required this.payloadType,
    required this.payloadNoun,
    required this.payloadClause,
    required this.payloadDamageRatio,
    this.cooldownSeconds = 0.45,
  });

  /// Weapon owning this trigger and payload profile.
  final WeaponId weaponId;

  /// Trigger event fired when this weapon scores hits.
  final TriggerEventType triggerType;

  /// Short prefix used when naming combos triggered by this weapon.
  final String triggerPrefix;

  /// Prose clause describing when this weapon triggers a partner payload.
  final String triggerClause;

  /// Mini-payload donated when a fused partner triggers this weapon.
  final MiniPayloadType payloadType;

  /// Short noun used when naming combos donating this payload.
  final String payloadNoun;

  /// Prose clause describing the donated mini-payload effect.
  final String payloadClause;

  /// Damage scaling ratio applied to triggering hit's base damage.
  final double payloadDamageRatio;

  /// Minimum cooldown in seconds per directional trigger->payload link.
  final double cooldownSeconds;
}

/// Canonical unordered pair of two distinct [WeaponId]s.
class WeaponPairKey {
  /// Creates a canonical sorted [WeaponPairKey] for two distinct weapons.
  factory WeaponPairKey(WeaponId a, WeaponId b) {
    if (a == b) {
      throw ArgumentError('A fusion pair requires two distinct weapons.');
    }
    return a.index <= b.index ? WeaponPairKey._(a, b) : WeaponPairKey._(b, a);
  }

  const WeaponPairKey._(this.first, this.second);

  /// Parses a serialized `'<first>__<second>'` string into a canonical key,
  /// or returns `null` if malformed or both halves are identical.
  static WeaponPairKey? tryParse(String raw) {
    final parts = raw.split('__');
    if (parts.length != 2) {
      return null;
    }
    final first = _findWeaponByName(parts[0]);
    final second = _findWeaponByName(parts[1]);
    if (first == null || second == null || first == second) {
      return null;
    }
    return WeaponPairKey(first, second);
  }

  static WeaponId? _findWeaponByName(String name) {
    for (final weapon in WeaponId.values) {
      if (weapon.name == name) {
        return weapon;
      }
    }
    return null;
  }

  /// Weapon with the lower enum index.
  final WeaponId first;

  /// Weapon with the higher enum index.
  final WeaponId second;

  /// Stable string identifier (`'<first>__<second>'`).
  String get id => '${first.name}__${second.name}';

  /// Whether [weapon] belongs to this pair.
  bool contains(WeaponId weapon) => first == weapon || second == weapon;

  /// Returns the partner weapon when [weapon] is in this pair, else `null`.
  WeaponId? partnerOf(WeaponId weapon) {
    if (weapon == first) {
      return second;
    }
    if (weapon == second) {
      return first;
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is WeaponPairKey &&
            other.first == first &&
            other.second == second);
  }

  @override
  int get hashCode => Object.hash(first, second);

  @override
  String toString() => 'WeaponPairKey($id)';
}

/// Directional Trigger -> Donated Mini-Payload fusion rule.
class DirectionalFusionSpec {
  /// Creates a [DirectionalFusionSpec].
  const DirectionalFusionSpec({
    required this.triggerWeapon,
    required this.payloadWeapon,
    required this.name,
    required this.description,
    required this.triggerType,
    required this.payloadType,
    required this.cooldownSeconds,
    required this.payloadDamageRatio,
  });

  /// Weapon whose hit triggers the donated mini-payload.
  final WeaponId triggerWeapon;

  /// Partner weapon donating its mini-payload.
  final WeaponId payloadWeapon;

  /// Unique generated combo title.
  final String name;

  /// Generated description combining trigger and donated payload clauses.
  final String description;

  /// Trigger event kind.
  final TriggerEventType triggerType;

  /// Donated mini-payload kind.
  final MiniPayloadType payloadType;

  /// Minimum cooldown in seconds between spawns on this link.
  final double cooldownSeconds;

  /// Damage multiplier applied to triggering damage.
  final double payloadDamageRatio;
}

/// Complete bidirectional metadata for one unordered weapon pair (1 of 45).
class FusionPairSpec {
  /// Creates a [FusionPairSpec].
  const FusionPairSpec({
    required this.pairKey,
    required this.weaponA,
    required this.weaponB,
    required this.pairName,
    required this.summary,
    required this.forward,
    required this.reverse,
  });

  /// Canonical pair key.
  final WeaponPairKey pairKey;

  /// Canonical first weapon.
  final WeaponId weaponA;

  /// Canonical second weapon.
  final WeaponId weaponB;

  /// Display title for this fusion pair.
  final String pairName;

  /// Concise summary combining both directional synergies.
  final String summary;

  /// [weaponA] triggering [weaponB]'s mini-payload.
  final DirectionalFusionSpec forward;

  /// [weaponB] triggering [weaponA]'s mini-payload.
  final DirectionalFusionSpec reverse;
}

/// Emitted the first time a fusion pair fires in combat.
class ComboDiscoveryEvent {
  /// Creates a [ComboDiscoveryEvent].
  const ComboDiscoveryEvent({
    required this.pairKey,
    required this.pairName,
    required this.triggerWeapon,
    required this.payloadWeapon,
    required this.discoveredAtSeconds,
    required this.totalDiscoveredCount,
  });

  /// Newly discovered pair.
  final WeaponPairKey pairKey;

  /// Display title of the discovered pair.
  final String pairName;

  /// Triggering weapon in the discovery event.
  final WeaponId triggerWeapon;

  /// Partner weapon donating the mini-payload.
  final WeaponId payloadWeapon;

  /// Combat timestamp when discovered.
  final double discoveredAtSeconds;

  /// Total unique pairs discovered so far (`1..45`).
  final int totalDiscoveredCount;
}

/// Realizable command produced by `PayloadDispatcher` for the Flame engine.
class PayloadSpawnCommand {
  /// Creates a [PayloadSpawnCommand].
  const PayloadSpawnCommand({
    required this.pairKey,
    required this.triggerWeapon,
    required this.payloadWeapon,
    required this.payloadType,
    required this.element,
    required this.damage,
    required this.originX,
    required this.originY,
    required this.targetEnemyId,
    required this.recursionDepth,
  });

  /// Pair responsible for this spawn.
  final WeaponPairKey pairKey;

  /// Weapon whose hit emitted this payload.
  final WeaponId triggerWeapon;

  /// Partner weapon providing the mini-payload.
  final WeaponId payloadWeapon;

  /// Mini-payload archetype to realize in Flame.
  final MiniPayloadType payloadType;

  /// Element of the donated mini-payload.
  final ElementType element;

  /// Scaled damage carried by this mini-payload.
  final double damage;

  /// Impact X origin for the spawned mini-payload.
  final double originX;

  /// Impact Y origin for the spawned mini-payload.
  final double originY;

  /// Enemy ID initially struck.
  final String targetEnemyId;

  /// Guarded recursion depth (`1`).
  final int recursionDepth;
}
