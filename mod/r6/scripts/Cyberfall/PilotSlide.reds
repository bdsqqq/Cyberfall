// The momentum slide in redscript: Titanfall's decay, slope pull and light steering, the landing
// slide, and the slide-start boost with its cooldown. Mirrors pilot-core/src/slide.rs and
// cyberfall-bridge/src/slide.rs; Golden.reds holds cases the Rust produced.

public func CfAirAccelerate(velocity: Vector4, wish: Vector4, wishCap: Float, accel: Float, dt: Float) -> Vector4 {
  let add: Float = wishCap - CfDot(velocity, wish);
  if add <= 0.0 {
    return velocity;
  };
  return CfAdd(velocity, CfScale(wish, MinF(accel * dt, add)));
}

public func CfBoostedSpeed(speed: Float, k: ref<CyberfallK>) -> Float {
  return MaxF(MinF(speed + k.slideBoostSpeed, k.slideBoostMax), speed);
}

// One frame of slide motion on horizontal velocity. `hasGround` is false when no ground normal was seen.
public func CfSlideVelocity(flatIn: Vector4, wish: Vector4, hasGround: Bool, ground: Vector4, k: ref<CyberfallK>, dt: Float) -> Vector4 {
  let flat: Vector4 = CfFlat(flatIn);
  let speed: Float = CfFlatLen(flat);
  let decel: Float = k.slideDecel + k.slideDecayRate * speed;
  let velocity: Vector4 = CfScale(CfNormOr(flat, CfV(0.0, 0.0, 0.0)), MaxF(speed - decel * dt, 0.0));
  if hasGround && ground.Z >= k.maxSlopeCos {
    // Gravity along the slope speeds a downhill slide and slows an uphill one.
    let pull: Vector4 = CfV(0.0, 0.0, -k.gravity);
    let along: Vector4 = CfSub(pull, CfScale(ground, CfDot(pull, ground)));
    velocity = CfAdd(velocity, CfScale(CfFlat(along), dt));
  };
  return CfFlat(CfAirAccelerate(velocity, wish, k.airWishCap, k.slideSteerAccel, dt));
}

public class CfSlide {
  public let k: ref<CyberfallK>;
  public let enabled: Bool;
  public let active: Bool;
  public let velocity: Vector4;
  public let air0: Vector4;
  public let air1: Vector4;
  public let sinceCrouchPress: Float;
  public let crouchHeldInAir: Bool;
  public let toggleArmed: Bool;
  public let hasLastBegin: Bool;
  public let lastBegin: Float;
  public let fresh: Bool;
  public let sprintSpeed: Float;
  public let wish: Vector4;
  public let crouchHeld: Bool;

  public final func Init(k: ref<CyberfallK>) -> Void {
    this.k = k;
    this.enabled = true;
    this.sinceCrouchPress = 1000000.0;
    this.Landed();
  }

  // The player's slide-speed percentage (1.0 is Titanfall): scales the boost and its cap.
  public final func SetScale(base: ref<CyberfallK>, speed: Float) -> Void {
    let scale: Float = ClampF(speed, 0.25, 2.0);
    this.k = base.Copy();
    this.k.slideBoostSpeed = base.slideBoostSpeed * scale;
    this.k.slideBoostMax = base.slideBoostMax * scale;
  }

  public final func NoteAir(vx: Float, vy: Float, crouchPressed: Bool, crouchHeld: Bool, toggleTap: Bool, dt: Float) -> Void {
    if toggleTap {
      this.toggleArmed = !this.toggleArmed;
    };
    this.air1 = this.air0;
    this.air0 = CfV(vx, vy, 0.0);
    this.sinceCrouchPress = crouchPressed ? 0.0 : this.sinceCrouchPress + dt;
    this.crouchHeldInAir = crouchHeld;
  }

  private final func AirSpeed() -> Float {
    return MaxF(CfFlatLen(this.air0), CfFlatLen(this.air1));
  }

  public final func WantsLanding() -> Bool {
    let crouched: Bool = this.crouchHeldInAir || this.toggleArmed || this.sinceCrouchPress <= this.k.slideCrouchWindow + 0.0001;
    return this.enabled && crouched && this.AirSpeed() >= this.k.slideEntrySpeed;
  }

  // Landed without sliding: the fall no longer counts.
  public final func Landed() -> Void {
    this.air0 = CfV(0.0, 0.0, 0.0);
    this.air1 = CfV(0.0, 0.0, 0.0);
    this.sinceCrouchPress = 1000000.0;
    this.crouchHeldInAir = false;
    this.toggleArmed = false;
  }

  public final func Begin(vx: Float, vy: Float, now: Float, fromLanding: Bool) -> Void {
    let current: Vector4 = CfV(vx, vy, 0.0);
    let speed: Float = CfFlatLen(current);
    let direction: Vector4 = CfNormOr(current, CfV(0.0, 0.0, 0.0));
    if fromLanding {
      speed = MaxF(speed, this.AirSpeed());
      if CfDot(direction, direction) <= 0.0 {
        direction = CfNormOr(this.air0, CfV(0.0, 0.0, 0.0));
      };
    };
    // The cooldown restarts on every slide, so chained slides don't boost twice.
    if !this.hasLastBegin || now - this.lastBegin >= this.k.slideBoostCooldown {
      speed = CfBoostedSpeed(speed, this.k);
    };
    this.hasLastBegin = true;
    this.lastBegin = now;
    this.velocity = CfScale(direction, speed);
    this.active = true;
    this.fresh = true;
    this.Landed();
  }

  public final func SetInput(forward: Float, right: Float, facingX: Float, facingY: Float, held: Bool) -> Void {
    let i: ref<CfInput> = new CfInput();
    i.forward = forward;
    i.right = right;
    i.facingX = facingX;
    i.facingY = facingY;
    this.wish = i.Wish();
    this.crouchHeld = held;
  }

  // One slide frame from the game's velocity and the ground normal (zero: none seen).
  // Returns whether the slide goes on.
  public final func Step(vx: Float, vy: Float, vz: Float, nx: Float, ny: Float, nz: Float, dt: Float) -> Bool {
    if !this.active {
      return false;
    };
    let reported: Vector4 = CfV(vx, vy, 0.0);
    let own: Vector4 = CfV(this.velocity.X, this.velocity.Y, 0.0);
    let held: Float = this.fresh ? CfFlatLen(own) : MinF(CfFlatLen(own), CfFlatLen(reported) + 0.5);
    let direction: Vector4 = own;
    if this.fresh {
      direction = CfNormOr(own, CfV(0.0, 0.0, 0.0));
    } else {
      if CfDot(reported, reported) > 0.000000000000000000000000000001 {
        direction = CfNormOr(reported, CfV(0.0, 0.0, 0.0));
      } else {
        direction = CfNormOr(own, CfV(0.0, 0.0, 0.0));
      };
    };
    this.fresh = false;
    let normal: Vector4 = CfV(nx, ny, nz);
    let hasGround: Bool = CfDot(normal, normal) > 0.000001;
    let ground: Vector4 = hasGround ? CfNormOr(normal, CfV(0.0, 0.0, 0.0)) : normal;
    let flat: Vector4 = CfSlideVelocity(CfScale(direction, held), this.wish, hasGround, ground, this.k, dt);
    // A slide at sprint speed or faster eases down to it, never below.
    if held >= this.sprintSpeed && CfFlatLen(flat) < this.sprintSpeed {
      let unit: Vector4 = CfNormOr(flat, direction);
      flat = CfScale(unit, this.sprintSpeed);
    };
    this.velocity = CfV(flat.X, flat.Y, vz);
    return CfFlatLen(flat) >= this.k.slideExitSpeed && this.crouchHeld;
  }

  public final func End() -> Void {
    this.active = false;
  }
}
