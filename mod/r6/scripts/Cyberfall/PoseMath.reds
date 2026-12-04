// REFERENCE SKETCH (compiles against the 2 Dec script stack; NOT RUN IN GAME).
// Cyberfall body pose, pure maths: gait phase, foot and hand targets. No game calls.
// Units: metres, seconds. p is V's feet (the physics position), n the wall normal (horizontal unit,
// pointing away from the wall), t the run direction (horizontal unit), f V's facing (horizontal unit).

public class CfPoseK {
  public let capsuleRadius: Float;
  public let hipHeight: Float;
  public let hipHalf: Float;
  public let legReach: Float;
  public let shoulderHeight: Float;
  public let shoulderHalf: Float;
  public let armReach: Float;
  public let footClear: Float;
  public let footHeight: Float;
  public let stanceHalf: Float;
  public let strideBase: Float;
  public let stridePerSpeed: Float;
  public let strideMin: Float;
  public let strideMax: Float;
  public let dutyMin: Float;
  public let dutyMax: Float;
  public let swingLift: Float;
  public let swingRise: Float;
  public let handFwd: Float;
  public let handHeight: Float;
  public let palmClear: Float;
  public let engageDelay: Float;
  public let sideOn: Float;
  public let sideOff: Float;
  public let behindDot: Float;
}

public func CfDefaultPoseK() -> ref<CfPoseK> {
  let k: ref<CfPoseK> = new CfPoseK();
  k.capsuleRadius = 0.40;
  k.hipHeight = 0.95;
  k.hipHalf = 0.09;
  k.legReach = 0.86;
  k.shoulderHeight = 1.45;
  k.shoulderHalf = 0.19;
  k.armReach = 0.62;
  k.footClear = 0.07;
  k.footHeight = 0.30;
  k.stanceHalf = 0.32;
  k.strideBase = 0.90;
  k.stridePerSpeed = 0.12;
  k.strideMin = 1.10;
  k.strideMax = 2.10;
  k.dutyMin = 0.16;
  k.dutyMax = 0.40;
  k.swingLift = 0.14;
  k.swingRise = 0.12;
  k.handFwd = 0.40;
  k.handHeight = 1.35;
  k.palmClear = 0.04;
  k.engageDelay = 0.10;
  k.sideOn = 0.40;
  k.sideOff = 0.25;
  k.behindDot = -0.50;
  return k;
}

// Slow-glide constants (Fable's IK-only plan, docs/pose.md): longer stride so about 1.5 steps a second, lower foot,
// shorter swing, planted legs near full extension so the knee has little room, no engage delay.
public func CfSlowPoseK() -> ref<CfPoseK> {
  let k: ref<CfPoseK> = CfDefaultPoseK();
  k.strideBase = 1.50;
  k.stridePerSpeed = 0.20;
  k.strideMin = 1.80;
  k.strideMax = 2.60;
  k.stanceHalf = 0.36;
  k.dutyMin = 0.14;
  k.dutyMax = 0.30;
  k.footHeight = 0.24;
  k.footClear = 0.10;
  k.swingLift = 0.10;
  k.swingRise = 0.06;
  k.legReach = 0.85;
  k.engageDelay = 0.0;
  return k;
}

public func CfFrac(x: Float) -> Float {
  return x - Cast<Float>(FloorF(x));
}

// Metres per step at this speed along the wall.
public func CfStride(speed: Float, k: ref<CfPoseK>) -> Float {
  return ClampF(k.strideBase + k.stridePerSpeed * AbsF(speed), k.strideMin, k.strideMax);
}

// Share of a foot's cycle spent planted.
public func CfDuty(stride: Float, k: ref<CfPoseK>) -> Float {
  return ClampF(k.stanceHalf / stride, k.dutyMin, k.dutyMax);
}

// One cycle is two steps. `distance` is what V moved along the wall this frame.
public func CfGaitAdvance(phase: Float, distance: Float, stride: Float) -> Float {
  return CfFrac(phase + AbsF(distance) / (2.0 * stride));
}

// A foot in wall coordinates: X along the run (ahead positive), Y off the wall, Z above V's feet.
// Planted for phase < duty, moving back at V's own speed; then it swings forward off the wall.
public func CfFootBody(phase: Float, stride: Float, duty: Float, k: ref<CfPoseK>) -> Vector4 {
  let half: Float = duty * stride;
  if phase < duty {
    return CfV(half * (1.0 - 2.0 * phase / duty), 0.0, k.footHeight);
  };
  let u: Float = (phase - duty) / (1.0 - duty);
  let s: Float = u * u * (3.0 - 2.0 * u);
  let lift: Float = SinF(3.14159265 * u);
  return CfV(half * (2.0 * s - 1.0), k.swingLift * lift, k.footHeight + k.swingRise * lift);
}

// Wall coordinates to the world. `gap` is the capsule-to-wall distance, `clear` how far the joint stays off the wall.
public func CfWallPoint(p: Vector4, n: Vector4, t: Vector4, gap: Float, body: Vector4, clear: Float, k: ref<CfPoseK>) -> Vector4 {
  let inward: Float = k.capsuleRadius + gap - clear - body.Y;
  return CfV(p.X + t.X * body.X - n.X * inward, p.Y + t.Y * body.X - n.Y * inward, p.Z + body.Z);
}

public func CfClampReach(origin: Vector4, target: Vector4, reach: Float) -> Vector4 {
  let d: Vector4 = CfSub(target, origin);
  let len: Float = SqrtF(CfDot(d, d));
  if len <= reach {
    return target;
  };
  return CfAdd(origin, CfScale(d, reach / len));
}

public func CfBodyRight(f: Vector4) -> Vector4 {
  return CfV(f.Y, -f.X, 0.0);
}

public func CfJoint(p: Vector4, f: Vector4, left: Bool, half: Float, height: Float) -> Vector4 {
  let r: Vector4 = CfBodyRight(f);
  let s: Float = left ? -half : half;
  return CfV(p.X + r.X * s, p.Y + r.Y * s, p.Z + height);
}

// Above 0 the wall is on V's right, below 0 on the left; near 0 it is ahead or behind.
public func CfWallSide(n: Vector4, f: Vector4) -> Float {
  return -CfDot(n, CfBodyRight(f));
}

// 1 facing the wall, -1 with V's back to it.
public func CfWallAhead(n: Vector4, f: Vector4) -> Float {
  return -CfDot(n, f);
}

// Where the wall-side palm rests: ahead of V along the wall, at chest height.
public func CfHandPoint(p: Vector4, n: Vector4, t: Vector4, f: Vector4, gap: Float, k: ref<CfPoseK>) -> Vector4 {
  let fw: Vector4 = CfNormOr(CfClip(CfFlat(f), n), t);
  let inward: Float = k.capsuleRadius + gap - k.palmClear;
  return CfV(p.X + fw.X * k.handFwd - n.X * inward, p.Y + fw.Y * k.handFwd - n.Y * inward, p.Z + k.handHeight);
}

public class CfFoot {
  public let offset: Float;
  public let planted: Bool;
  public let plant: Vector4;
  public let justPlanted: Bool;
  public let justLifted: Bool;
}

public class CfGait {
  public let phase: Float;
  public let steps: Int32;
  public let left: ref<CfFoot>;
  public let right: ref<CfFoot>;

  public final func Reset() -> Void {
    this.phase = 0.0;
    this.steps = 0;
    this.left = new CfFoot();
    this.right = new CfFoot();
    this.right.offset = 0.5;
  }
}

// World target for one foot. A planted foot stays where it landed (kept on the wall if the wall bends),
// and no target is ever further from the hip than the leg is long.
public func CfFootTarget(foot: ref<CfFoot>, phase: Float, stride: Float, duty: Float, p: Vector4, n: Vector4, t: Vector4, f: Vector4, gap: Float, left: Bool, k: ref<CfPoseK>) -> Vector4 {
  let ph: Float = CfFrac(phase + foot.offset);
  let world: Vector4 = CfWallPoint(p, n, t, gap, CfFootBody(ph, stride, duty, k), k.footClear, k);
  foot.justPlanted = false;
  foot.justLifted = false;
  if ph < duty {
    if !foot.planted {
      foot.planted = true;
      foot.plant = world;
      foot.justPlanted = true;
    };
    let off: Float = CfDot(CfSub(foot.plant, p), n) + k.capsuleRadius + gap - k.footClear;
    world = CfSub(foot.plant, CfScale(n, off));
  } else {
    if foot.planted {
      foot.planted = false;
      foot.justLifted = true;
    };
  };
  return CfClampReach(CfJoint(p, f, left, k.hipHalf, k.hipHeight), world, k.legReach);
}
