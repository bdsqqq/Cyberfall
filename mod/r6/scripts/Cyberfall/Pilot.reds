// The wall controller in redscript: friction, stick sectors, kick, same-wall and bend rules,
// wall bridging and the late-kick window. Pure maths plus one state object; no game calls.
// Mirrors crates/pilot-core/src/wall.rs and the step in crates/cyberfall-bridge/src/lib.rs;
// Golden.reds holds cases the Rust produced and CyberfallSelfTest replays them.
// Units: metres, seconds, radians. Wall normals are horizontal unit vectors pointing away from the wall.

// Every number the controller reads (generated into Constants.reds from tuning/pilot.toml).
public class CyberfallK {
  public let wallMaxNormalZ: Float;
  public let minSpeed: Float;
  public let maxAwaySpeed: Float;
  public let speed: Float;
  public let accelRate: Float;
  public let timeLimit: Float;
  public let stickDistance: Float;
  public let grabDistance: Float;
  public let entryUpSpeed: Float;
  public let sameWallDelay: Float;
  public let sameWallDot: Float;
  public let friction: Float;
  public let brakeScale: Float;
  public let slipStart: Float;
  public let sinkRamp: Float;
  public let lift: Float;
  public let verticalDamping: Float;
  public let gravity: Float;
  public let angleChangeMinCos: Float;
  public let detachDot: Float;
  public let stallSpeed: Float;
  public let kickOut: Float;
  public let kickUp: Float;
  public let kickAlong: Float;
  public let kickIn: Float;
  public let fallOffPush: Float;
  public let rollDeg: Float;
  public let rollRateDeg: Float;
  public let maxWallDt: Float;
  public let glue: Float;
  public let lostGrace: Float;
  public let entryKeep: Float;
  public let minHeights: Float;
  public let lateKickWindow: Float;
  public let groundClearance: Float;
  public let slideDecel: Float;
  public let slideDecayRate: Float;
  public let slideBoostSpeed: Float;
  public let slideBoostMax: Float;
  public let slideBoostCooldown: Float;
  public let slideSteerAccel: Float;
  public let slideExitSpeed: Float;
  public let slideEntrySpeed: Float;
  public let slideCrouchWindow: Float;
  public let airWishCap: Float;
  public let maxSlopeCos: Float;

  public final func Copy() -> ref<CyberfallK> {
    let k: ref<CyberfallK> = new CyberfallK();
    k.wallMaxNormalZ = this.wallMaxNormalZ;
    k.minSpeed = this.minSpeed;
    k.maxAwaySpeed = this.maxAwaySpeed;
    k.speed = this.speed;
    k.accelRate = this.accelRate;
    k.timeLimit = this.timeLimit;
    k.stickDistance = this.stickDistance;
    k.grabDistance = this.grabDistance;
    k.entryUpSpeed = this.entryUpSpeed;
    k.sameWallDelay = this.sameWallDelay;
    k.sameWallDot = this.sameWallDot;
    k.friction = this.friction;
    k.brakeScale = this.brakeScale;
    k.slipStart = this.slipStart;
    k.sinkRamp = this.sinkRamp;
    k.lift = this.lift;
    k.verticalDamping = this.verticalDamping;
    k.gravity = this.gravity;
    k.angleChangeMinCos = this.angleChangeMinCos;
    k.detachDot = this.detachDot;
    k.stallSpeed = this.stallSpeed;
    k.kickOut = this.kickOut;
    k.kickUp = this.kickUp;
    k.kickAlong = this.kickAlong;
    k.kickIn = this.kickIn;
    k.fallOffPush = this.fallOffPush;
    k.rollDeg = this.rollDeg;
    k.rollRateDeg = this.rollRateDeg;
    k.maxWallDt = this.maxWallDt;
    k.glue = this.glue;
    k.lostGrace = this.lostGrace;
    k.entryKeep = this.entryKeep;
    k.minHeights = this.minHeights;
    k.lateKickWindow = this.lateKickWindow;
    k.groundClearance = this.groundClearance;
    k.slideDecel = this.slideDecel;
    k.slideDecayRate = this.slideDecayRate;
    k.slideBoostSpeed = this.slideBoostSpeed;
    k.slideBoostMax = this.slideBoostMax;
    k.slideBoostCooldown = this.slideBoostCooldown;
    k.slideSteerAccel = this.slideSteerAccel;
    k.slideExitSpeed = this.slideExitSpeed;
    k.slideEntrySpeed = this.slideEntrySpeed;
    k.slideCrouchWindow = this.slideCrouchWindow;
    k.airWishCap = this.airWishCap;
    k.maxSlopeCos = this.maxSlopeCos;
    return k;
  }
}

// ---- vector helpers (3D, w ignored) ----

public func CfV(x: Float, y: Float, z: Float) -> Vector4 {
  return new Vector4(x, y, z, 0.0);
}

public func CfDot(a: Vector4, b: Vector4) -> Float {
  return a.X * b.X + a.Y * b.Y + a.Z * b.Z;
}

public func CfAdd(a: Vector4, b: Vector4) -> Vector4 {
  return CfV(a.X + b.X, a.Y + b.Y, a.Z + b.Z);
}

public func CfSub(a: Vector4, b: Vector4) -> Vector4 {
  return CfV(a.X - b.X, a.Y - b.Y, a.Z - b.Z);
}

public func CfScale(a: Vector4, s: Float) -> Vector4 {
  return CfV(a.X * s, a.Y * s, a.Z * s);
}

public func CfFlat(a: Vector4) -> Vector4 {
  return CfV(a.X, a.Y, 0.0);
}

public func CfFlatLen(a: Vector4) -> Float {
  return SqrtF(a.X * a.X + a.Y * a.Y);
}

// Remove the part of `v` that points into a surface with unit normal `n`.
public func CfClip(v: Vector4, n: Vector4) -> Vector4 {
  return CfSub(v, CfScale(n, CfDot(v, n)));
}

// Unit vector, or `fallback` for a zero one (glam's normalize_or / normalize_or_zero).
public func CfNormOr(v: Vector4, fallback: Vector4) -> Vector4 {
  let l2: Float = CfDot(v, v);
  if l2 <= 0.0 {
    return fallback;
  };
  return CfScale(v, 1.0 / SqrtF(l2));
}

// ---- stick ----

// The player's input as the controller reads it. Facing is the camera's horizontal forward.
public class CfInput {
  public let forward: Float;
  public let right: Float;
  public let facingX: Float;
  public let facingY: Float;
  public let jump: Bool;
  public let crouch: Bool;

  // Unit horizontal direction the stick pushes toward, or zero.
  public final func Wish() -> Vector4 {
    let f: Vector4 = this.Forward();
    let r: Vector4 = this.Right();
    return CfNormOr(CfAdd(CfScale(f, this.forward), CfScale(r, this.right)), CfV(0.0, 0.0, 0.0));
  }

  public final func Forward() -> Vector4 {
    let len: Float = SqrtF(this.facingX * this.facingX + this.facingY * this.facingY);
    if len <= 0.0 {
      return CfV(1.0, 0.0, 0.0);
    };
    return CfV(this.facingX / len, this.facingY / len, 0.0);
  }

  public final func Right() -> Vector4 {
    let f: Vector4 = this.Forward();
    return CfV(f.Y, -f.X, 0.0);
  }
}

// 0 forward, 1 neutral or into the wall, 2 backward, 3 away from the wall.
public func CfWishAlong(wish: Vector4, velocity: Vector4, normal: Vector4) -> Int32 {
  if CfDot(wish, wish) <= 0.0 {
    return 1;
  };
  let along: Float = CfDot(wish, CfRunTangent(velocity, normal));
  let away: Float = CfDot(wish, normal);
  if AbsF(along) >= AbsF(away) {
    return along >= 0.0 ? 0 : 2;
  };
  return away > 0.0 ? 3 : 1;
}

// The way V is already going along the wall.
public func CfRunTangent(velocity: Vector4, normal: Vector4) -> Vector4 {
  let side: Vector4 = CfV(-normal.Y, normal.X, 0.0);
  return CfDot(velocity, side) >= 0.0 ? side : CfScale(side, -1.0);
}

// ---- the rules ----

public func CfIsWall(normal: Vector4, k: ref<CyberfallK>) -> Bool {
  return AbsF(normal.Z) < k.wallMaxNormalZ;
}

public func CfEntryVelocity(velocity: Vector4, normal: Vector4, k: ref<CyberfallK>) -> Vector4 {
  let v: Vector4 = CfClip(velocity, normal);
  v.Z = MinF(v.Z + k.entryUpSpeed, k.entryUpSpeed);
  return v;
}

// `wish` is the move input, not the look: its part along the wall adds kickAlong, its part into
// the wall takes kickIn * dot^2 off the push away from the wall.
public func CfKickVelocity(velocity: Vector4, normal: Vector4, wishIn: Vector4, k: ref<CyberfallK>) -> Vector4 {
  let wish: Vector4 = CfFlat(wishIn);
  let toward: Float = CfDot(wish, normal);
  let v: Vector4 = CfAdd(CfAdd(CfClip(velocity, normal), CfScale(CfClip(wish, normal), k.kickAlong)), CfScale(normal, k.kickOut));
  if toward < 0.0 {
    v = CfSub(v, CfScale(normal, toward * toward * k.kickIn));
  };
  v.Z = k.kickUp;
  return v;
}

public func CfRunVelocity(velocity: Vector4, normal: Vector4, elapsed: Float, dt: Float, wish: Vector4, k: ref<CyberfallK>) -> Vector4 {
  let side: Vector4 = CfV(-normal.Y, normal.X, 0.0);
  let wishSide: Float = CfDot(wish, side);
  let horizontal: Vector4;
  if CfDot(wish, wish) > 0.0 && AbsF(wishSide) >= AbsF(CfDot(wish, normal)) {
    // The stick points along the wall: that way is forward. `a` is below zero while V still moves the other way.
    let dir: Vector4 = wishSide >= 0.0 ? side : CfScale(side, -1.0);
    let a: Float = CfDot(velocity, dir);
    if a < -k.stallSpeed {
      a = a * ExpF(-k.friction * k.brakeScale * dt);
    } else {
      if a < k.speed {
        a = k.speed - (k.speed - a) * ExpF(-k.accelRate * dt);
      } else {
        a = k.speed + (a - k.speed) * ExpF(-k.friction * dt);
      };
    };
    horizontal = CfScale(dir, a);
  } else {
    let tangent: Vector4 = CfRunTangent(velocity, normal);
    horizontal = CfScale(tangent, CfDot(velocity, tangent) * ExpF(-k.friction * dt));
  };
  let slip: Float = MaxF(elapsed - k.slipStart, 0.0);
  let target: Float = k.lift - k.sinkRamp * elapsed - k.gravity * slip;
  let vertical: Float = velocity.Z + k.verticalDamping * (target - velocity.Z) * dt;
  return CfV(horizontal.X, horizontal.Y, vertical);
}

// ---- wall state ----

public class CfWallState {
  public let running: Bool;
  public let normal: Vector4;
  public let elapsed: Float;
  public let lastNormal: Vector4;
  public let timeSinceWall: Float;
  public let groundedSinceWall: Bool;
  // The stick is turning the run around: slow is expected, so a stall does not end the run.
  public let turning: Bool;

  public final func Reset() -> Void {
    this.running = false;
    this.turning = false;
    this.normal = CfV(0.0, 0.0, 0.0);
    this.elapsed = 0.0;
    this.lastNormal = CfV(0.0, 0.0, 0.0);
    this.timeSinceWall = 0.0;
    this.groundedSinceWall = true;
  }

  public final func Copy() -> ref<CfWallState> {
    let s: ref<CfWallState> = new CfWallState();
    s.running = this.running;
    s.normal = this.normal;
    s.elapsed = this.elapsed;
    s.lastNormal = this.lastNormal;
    s.timeSinceWall = this.timeSinceWall;
    s.groundedSinceWall = this.groundedSinceWall;
    s.turning = this.turning;
    return s;
  }

  // Not running, remembering the wall just left.
  public final func Left() -> ref<CfWallState> {
    let s: ref<CfWallState> = this.Copy();
    s.running = false;
    s.turning = false;
    s.lastNormal = this.normal;
    s.timeSinceWall = 0.0;
    s.groundedSinceWall = false;
    return s;
  }
}

public func CfSameWall(state: ref<CfWallState>, normal: Vector4, k: ref<CyberfallK>) -> Bool {
  return !state.groundedSinceWall && state.timeSinceWall < k.sameWallDelay && CfDot(state.lastNormal, normal) >= k.sameWallDot;
}

public func CfStartAllowed(state: ref<CfWallState>, velocity: Vector4, normal: Vector4, groundClear: Bool, k: ref<CyberfallK>) -> Bool {
  if CfFlatLen(CfClip(velocity, normal)) < k.minSpeed || CfDot(CfFlat(velocity), normal) > k.maxAwaySpeed {
    return false;
  };
  return !CfSameWall(state, normal, k) && groundClear;
}

// What the host saw beside the player.
public class CfReading {
  public let has: Bool;
  public let normal: Vector4;
  public let distance: Float;
  public let heights: Int32;
}

public class CfStep {
  public let velocity: Vector4;
  public let state: ref<CfWallState>;
  public let started: Bool;
  public let kicked: Bool;
  public let ended: Int32;
  public let roll: Float;
  public let refresh: Bool;
}

// Camera lean away from the wall.
public func CfRollTarget(input: ref<CfInput>, normal: Vector4, k: ref<CyberfallK>) -> Float {
  let side: Float = ClampF(CfDot(input.Right(), CfScale(normal, -1.0)), -1.0, 1.0);
  return -side * Deg2Rad(k.rollDeg);
}

// One slice of wall logic. `has` and `rNormal`/`rDistance` are the reading (already bridged).
public func CfSingle(state: ref<CfWallState>, velocity: Vector4, has: Bool, rNormal: Vector4, rDistance: Float, groundClear: Bool, input: ref<CfInput>, k: ref<CyberfallK>, dt: Float) -> ref<CfStep> {
  let out: ref<CfStep> = new CfStep();
  out.velocity = velocity;
  out.state = state;
  out.ended = 0;
  let wish: Vector4 = input.Wish();
  let reach: Float = state.running ? k.stickDistance : k.grabDistance;
  let touching: Bool = has && CfIsWall(rNormal, k) && rDistance <= reach;

  if !state.running {
    if !touching {
      return out;
    };
    let normal: Vector4 = CfNormOr(CfFlat(rNormal), CfV(0.0, 0.0, 0.0));
    if CfDot(wish, normal) > k.detachDot || !CfStartAllowed(state, velocity, normal, groundClear, k) {
      return out;
    };
    let started: ref<CfWallState> = state.Copy();
    started.running = true;
    started.turning = false;
    started.normal = normal;
    started.elapsed = 0.0;
    out.velocity = CfEntryVelocity(velocity, normal, k);
    out.state = started;
    out.started = true;
    out.roll = CfRollTarget(input, normal, k);
    out.refresh = true;
    return out;
  };

  let s: ref<CfWallState> = state.Copy();
  let ended: Int32 = 0;
  let sector: Int32 = CfWishAlong(wish, velocity, s.normal);
  if sector == 2 {
    s.turning = true;
  } else {
    if sector != 0 || CfFlatLen(velocity) >= k.stallSpeed {
      s.turning = false;
    };
  };
  if input.jump {
    ended = 1;
  } else {
    if s.elapsed >= k.timeLimit {
      ended = 2;
    } else {
      if input.crouch || CfDot(wish, s.normal) > k.detachDot || (!s.turning && CfFlatLen(velocity) < k.stallSpeed) {
        ended = 3;
      } else {
        if touching {
          let next: Vector4 = CfNormOr(CfFlat(rNormal), s.normal);
          if CfDot(next, s.normal) < k.angleChangeMinCos {
            ended = 4;
          } else {
            s.normal = next;
          };
        } else {
          ended = 4;
        };
      };
    };
  };

  if ended == 0 {
    out.velocity = CfRunVelocity(velocity, s.normal, s.elapsed, dt, wish, k);
    s.elapsed += dt;
    out.state = s;
    out.roll = CfRollTarget(input, s.normal, k);
    return out;
  };
  if ended == 1 {
    out.velocity = CfKickVelocity(velocity, s.normal, wish, k);
    out.kicked = true;
  } else {
    out.velocity = CfAdd(velocity, CfScale(s.normal, k.fallOffPush));
  };
  out.state = s.Left();
  out.ended = ended;
  return out;
}

// One frame, split into slices of at most maxWallDt.
public func CfWallStep(state: ref<CfWallState>, velocity: Vector4, has: Bool, rNormal: Vector4, rDistance: Float, groundClear: Bool, input: ref<CfInput>, k: ref<CyberfallK>, dt: Float) -> ref<CfStep> {
  let pieces: Int32 = Max(CeilF(dt / k.maxWallDt), 1);
  let piece: Float = dt / Cast<Float>(pieces);
  let out: ref<CfStep> = CfSingle(state, velocity, has, rNormal, rDistance, groundClear, input, k, piece);
  let i: Int32 = 1;
  while i < pieces {
    if !out.state.running {
      break;
    };
    let next: ref<CfStep> = CfSingle(out.state, out.velocity, has, rNormal, rDistance, groundClear, input, k, piece);
    next.started = out.started || next.started;
    next.kicked = out.kicked || next.kicked;
    next.refresh = out.refresh || next.refresh;
    out = next;
    i += 1;
  };
  return out;
}

// ---- the controller: wall step plus the host-facing rules (bridging, late kick, glue) ----

public class CfWall {
  public let k: ref<CyberfallK>;
  public let state: ref<CfWallState>;
  public let velocity: Vector4;
  public let last: ref<CfStep>;
  public let reading: ref<CfReading>;
  public let input: ref<CfInput>;
  public let cameraRoll: Float;
  public let missingFor: Float;
  public let prevSpeed: Float;
  public let kickWindow: Float;
  public let kickNormal: Vector4;
  public let runSpeed: Float;

  public final func Init(k: ref<CyberfallK>) -> Void {
    this.k = k;
    this.state = new CfWallState();
    this.state.Reset();
    this.reading = new CfReading();
    this.input = new CfInput();
    this.last = null;
  }

  public final func Reset() -> Void {
    this.state.Reset();
    this.last = null;
    this.cameraRoll = 0.0;
    this.missingFor = 0.0;
    this.prevSpeed = 0.0;
    this.kickWindow = 0.0;
  }

  public final func TouchedGround() -> Void {
    this.prevSpeed = 0.0;
    this.kickWindow = 0.0;
    this.state.running = false;
    this.state.groundedSinceWall = true;
  }

  // An air dash or a state change took V off the wall.
  public final func AirDash() -> Void {
    if this.state.running {
      this.state = this.state.Left();
    };
  }

  public final func AdvanceAir(dt: Float) -> Void {
    if !this.state.running {
      this.state.timeSinceWall += dt;
    };
  }

  public final func Running() -> Bool {
    return this.state.running;
  }

  public final func Started() -> Bool {
    return IsDefined(this.last) && this.last.started;
  }

  public final func Ended() -> Int32 {
    return IsDefined(this.last) ? this.last.ended : 0;
  }

  public final func RefreshAirMoves() -> Bool {
    return IsDefined(this.last) && this.last.refresh;
  }

  public final func Roll() -> Float {
    return IsDefined(this.last) ? this.last.roll : 0.0;
  }

  // Eases the camera toward the lean. A huge dt snaps it level.
  public final func CameraRoll(dt: Float) -> Float {
    let target: Float = this.state.running ? this.Roll() : 0.0;
    let step: Float = Deg2Rad(this.k.rollRateDeg) * dt;
    let gap: Float = target - this.cameraRoll;
    if AbsF(gap) <= step {
      this.cameraRoll = target;
    } else {
      this.cameraRoll = this.cameraRoll + (gap > 0.0 ? step : -step);
    };
    return this.cameraRoll;
  }

  // Mid-run, a missing wall (pipe, seam, window) is taken to still be there for a short grace.
  private final func Bridged(dt: Float) -> ref<CfReading> {
    let r: ref<CfReading> = new CfReading();
    r.has = this.reading.has && Cast<Float>(this.reading.heights) >= this.k.minHeights;
    r.normal = this.reading.normal;
    r.distance = this.reading.distance;
    let counts: Bool = r.has && CfIsWall(r.normal, this.k) && r.distance <= this.k.stickDistance;
    let gap: Bool = this.state.running && !counts;
    if !gap {
      this.missingFor = 0.0;
      return r;
    };
    if this.missingFor + dt > this.k.lostGrace + 0.0001 {
      return r;
    };
    this.missingFor += dt;
    r.has = true;
    r.normal = this.state.normal;
    r.distance = 0.0;
    return r;
  }

  // Jump pressed just after leaving a wall without a kick: kick off it anyway.
  private final func LateKick() -> Bool {
    this.velocity = CfKickVelocity(this.velocity, this.kickNormal, this.input.Wish(), this.k);
    this.kickWindow = 0.0;
    let s: ref<CfStep> = new CfStep();
    s.velocity = this.velocity;
    s.state = this.state;
    s.kicked = true;
    s.ended = 1;
    this.last = s;
    return false;
  }

  // One frame. Returns whether V is wallrunning.
  public final func Step(groundClear: Bool, dt: Float) -> Bool {
    if !this.state.running && this.input.jump && this.kickWindow > 0.0 {
      return this.LateKick();
    };
    this.kickWindow = MaxF(this.kickWindow - dt, 0.0);
    let speedNow: Float = CfFlatLen(this.velocity);
    let entrySpeed: Float = MaxF(speedNow, this.prevSpeed);
    this.prevSpeed = speedNow;
    let seen: ref<CfReading> = this.Bridged(dt);
    let out: ref<CfStep> = CfWallStep(this.state, this.velocity, seen.has, seen.normal, seen.distance, groundClear, this.input, this.k, dt);
    this.state = out.state;
    this.velocity = out.velocity;
    if out.ended != 0 && out.ended != 1 {
      this.kickWindow = this.k.lateKickWindow;
      this.kickNormal = this.state.lastNormal;
    };
    if out.started {
      // Into-wall speed is lost on entry unless entryKeep says otherwise.
      let h: Vector4 = CfFlat(this.velocity);
      let along: Float = CfFlatLen(this.velocity);
      if along >= 0.0001 {
        let target: Float = along + MaxF(entrySpeed - along, 0.0) * this.k.entryKeep;
        this.velocity = CfV(h.X * (target / along), h.Y * (target / along), this.velocity.Z);
      };
      this.runSpeed = 0.0;
    };
    if this.state.running {
      // Bumps and bends cost no speed along the wall, up to the wall's own top speed.
      let n: Vector4 = this.state.normal;
      let alongV: Vector4 = CfFlat(CfSub(this.velocity, CfScale(n, CfDot(this.velocity, n))));
      let speed: Float = CfFlatLen(alongV);
      if this.state.turning {
        // A turn the player asked for is not a bump: nothing is given back.
        this.runSpeed = MinF(speed, this.k.speed);
      } else {
        if speed > 0.001 && speed < this.runSpeed {
          this.velocity = CfAdd(this.velocity, CfScale(alongV, this.runSpeed / speed - 1.0));
        };
        this.runSpeed = MinF(MaxF(this.runSpeed, speed), this.k.speed);
      };
      this.velocity = CfSub(this.velocity, CfScale(n, this.k.glue));
    };
    this.last = out;
    return this.state.running;
  }
}
