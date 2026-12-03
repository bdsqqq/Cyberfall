// Reads pilot.yaml (TweakXL flats under Cyberfall.*) into the controller's constants.
// Titanfall values are in Titanfall units and become metres through host.metresPerUnit; est.* are
// already metres and seconds. If any key can't be read, the built-in defaults (Constants.reds) apply
// whole, never a mix, and the session line says so.

public class CyberfallTweakReader {
  public let missing: Int32;
  public let names: String;

  public final func F(key: String) -> Float {
    let v: Float = TweakDBInterface.GetFloat(TDBID.Create("Cyberfall." + key), -1000000000.0);
    if v < -999999999.0 {
      this.missing += 1;
      if this.missing <= 6 {
        this.names += key + ",";
      };
    };
    return v;
  }
}

// What the last build of the constants came from.
public class CyberfallTweaksStatus {
  public let ok: Bool;
  public let missing: Int32;
  public let names: String;

  public final func Line() -> String {
    return (this.ok ? "ok" : "missing") + " n=" + IntToString(this.missing) + " keys=" + this.names;
  }
}

// The constants from pilot.yaml, unscaled. On any missing key, the built-in set whole.
public func CyberfallBaseK(status: ref<CyberfallTweaksStatus>) -> ref<CyberfallK> {
  let r: ref<CyberfallTweakReader> = new CyberfallTweakReader();
  let k: ref<CyberfallK> = new CyberfallK();
  let m: Float = r.F("host.metresPerUnit");
  let launch: Float = r.F("host.launchScale");
  k.wallMaxNormalZ = r.F("est.wallMaxNormalZ");
  k.minSpeed = r.F("est.wallrunMinSpeed");
  k.maxAwaySpeed = r.F("est.wallrunMaxAwaySpeed");
  k.speed = r.F("est.wallrunSpeed");
  k.accelRate = r.F("est.wallrunAccelRate");
  k.timeLimit = r.F("tf.wallrunTimeLimit");
  k.stickDistance = r.F("host.sensorReach");
  k.grabDistance = r.F("host.grabDistance");
  k.entryUpSpeed = r.F("est.wallrunEntryUpSpeed");
  k.sameWallDelay = r.F("tf.wallrunSameWallDelay");
  k.sameWallDot = r.F("est.wallrunSameWallDot");
  k.friction = r.F("tf.wallrunFriction");
  k.brakeScale = r.F("est.wallrunBrakeScale");
  k.slipStart = r.F("tf.wallrunSlipStartTime");
  k.sinkRamp = r.F("est.wallrunSinkRamp");
  k.lift = r.F("est.wallrunLift");
  k.verticalDamping = r.F("est.wallrunVerticalDamping");
  k.gravity = r.F("est.gravity");
  k.angleChangeMinCos = r.F("tf.wallrunAngleChangeMinCos");
  k.detachDot = r.F("tf.wallrunDetachDot");
  k.stallSpeed = r.F("est.wallrunStallSpeed");
  k.kickOut = r.F("tf.wallrunJumpOutwardSpeed") * m * launch;
  k.kickUp = r.F("tf.wallrunJumpUpSpeed") * m * launch;
  k.kickAlong = r.F("tf.wallrunJumpInputDirSpeed") * m * launch;
  k.kickIn = r.F("tf.wallrunJumpInwardSpeed") * m * launch;
  k.fallOffPush = r.F("est.wallFallOffPush");
  k.rollDeg = r.F("est.rollDeg");
  k.rollRateDeg = r.F("est.rollRateDeg");
  k.maxWallDt = r.F("est.maxWallDt");
  k.glue = r.F("host.glueSpeed");
  k.lostGrace = r.F("host.lostWallGrace");
  k.entryKeep = r.F("host.entryKeep");
  k.minHeights = r.F("host.minHeights");
  k.lateKickWindow = r.F("host.lateKickWindow");
  k.groundClearance = r.F("est.groundClearance");
  k.slideDecel = r.F("tf.slideDecel") * m;
  k.slideDecayRate = -LogF(r.F("tf.slideVelocityDecay"));
  k.slideBoostSpeed = r.F("est.slideBoostSpeed");
  k.slideBoostMax = r.F("est.slideBoostMax");
  k.slideBoostCooldown = r.F("est.slideBoostCooldown");
  k.slideSteerAccel = r.F("est.slideSteerAccel");
  k.slideExitSpeed = r.F("est.slideExitSpeed");
  k.slideEntrySpeed = r.F("est.slideEntrySpeed");
  k.slideCrouchWindow = r.F("est.slideCrouchWindow");
  k.airWishCap = r.F("est.airWishCap");
  k.maxSlopeCos = CosF(Deg2Rad(r.F("est.maxSlopeDeg")));
  status.ok = r.missing == 0;
  status.missing = r.missing;
  status.names = r.names;
  if r.missing > 0 {
    return CyberfallDefaultK();
  };
  return k;
}

// The player's two percentages (1.0 is the tuned feel). `speed` scales the wallrun goal speed, the
// horizontal kick and the slide boost together; `tilt` scales the camera lean.
public func CyberfallScaleK(base: ref<CyberfallK>, speed: Float, tilt: Float) -> ref<CyberfallK> {
  let k: ref<CyberfallK> = base.Copy();
  let s: Float = ClampF(speed, 0.25, 2.0);
  k.speed = base.speed * s;
  k.kickOut = base.kickOut * s;
  k.kickAlong = base.kickAlong * s;
  k.kickIn = base.kickIn * s;
  k.slideBoostSpeed = base.slideBoostSpeed * s;
  k.slideBoostMax = base.slideBoostMax * s;
  k.rollDeg = base.rollDeg * ClampF(tilt, 0.0, 2.0);
  return k;
}

// Largest difference between two sets of constants, for the session self-check.
public func CyberfallKDiff(a: ref<CyberfallK>, b: ref<CyberfallK>) -> Float {
  let d: Float = 0.0;
  d = MaxF(d, AbsF(a.speed - b.speed));
  d = MaxF(d, AbsF(a.timeLimit - b.timeLimit));
  d = MaxF(d, AbsF(a.kickOut - b.kickOut));
  d = MaxF(d, AbsF(a.kickUp - b.kickUp));
  d = MaxF(d, AbsF(a.kickAlong - b.kickAlong));
  d = MaxF(d, AbsF(a.kickIn - b.kickIn));
  d = MaxF(d, AbsF(a.friction - b.friction));
  d = MaxF(d, AbsF(a.slideDecel - b.slideDecel));
  d = MaxF(d, AbsF(a.slideDecayRate - b.slideDecayRate));
  d = MaxF(d, AbsF(a.slideBoostMax - b.slideBoostMax));
  d = MaxF(d, AbsF(a.maxSlopeCos - b.maxSlopeCos));
  d = MaxF(d, AbsF(a.gravity - b.gravity));
  d = MaxF(d, AbsF(a.stickDistance - b.stickDistance));
  d = MaxF(d, AbsF(a.lateKickWindow - b.lateKickWindow));
  return d;
}
