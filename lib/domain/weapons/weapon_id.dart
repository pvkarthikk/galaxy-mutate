/// Canonical identifiers for all 10 modular turret weapons (5 elements × 2).
enum WeaponId {
  aeroShotgun,
  hyperRailgun,
  flamewheel,
  skyBarrage,
  teslaCoil,
  stormSpire,
  prismLaser,
  focusBeam,
  hivePod,
  gravityVortex,
}

/// Mechanical delivery archetype implemented by each weapon renderer.
enum WeaponDeliveryKind {
  coneProjectiles,
  piercingRail,
  bouncingSawblade,
  missileSalvo,
  chainLightning,
  skyBolt,
  sweepingBeam,
  lockOnBeam,
  homingSwarm,
  gravityWell,
}
