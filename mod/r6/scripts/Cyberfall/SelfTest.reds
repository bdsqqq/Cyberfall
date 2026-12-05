// Replays the cases in Golden.reds (produced by the Rust controller) through the redscript port.
// Run once per session from CyberfallLogSession; the result is one `selftest` log line.

// The old four-percentage scaling, kept only to replay the golden scenarios generated with it.
public func CfScaledForTest(base: ref<CyberfallK>, length: Float, speed: Float, kick: Float, tilt: Float) -> ref<CyberfallK> {
  let k: ref<CyberfallK> = base.Copy();
  let kickScale: Float = ClampF(kick, 0.25, 2.0);
  k.timeLimit = base.timeLimit * ClampF(length, 0.25, 2.0);
  k.speed = base.speed * ClampF(speed, 0.25, 2.0);
  k.kickOut = base.kickOut * kickScale;
  k.kickUp = base.kickUp * kickScale;
  k.kickAlong = base.kickAlong * kickScale;
  k.rollDeg = base.rollDeg * ClampF(tilt, 0.0, 2.0);
  return k;
}

public class CfTally {
  public let pass: Int32;
  public let fail: Int32;
  public let first: String;

  public final func Check(name: String, got: Float, want: Float, tol: Float) -> Void {
    if AbsF(got - want) <= tol {
      this.pass += 1;
    } else {
      this.fail += 1;
      if StrLen(this.first) == 0 {
        this.first = name + " got " + FloatToStringPrec(got, 5) + " want " + FloatToStringPrec(want, 5);
      };
    };
  }

  public final func CheckV(name: String, got: Vector4, x: Float, y: Float, z: Float, tol: Float) -> Void {
    this.Check(name + ".x", got.X, x, tol);
    this.Check(name + ".y", got.Y, y, tol);
    this.Check(name + ".z", got.Z, z, tol);
  }
}

public func CyberfallSelfTest() -> String {
  let t: ref<CfTally> = new CfTally();
  let k: ref<CyberfallK> = CyberfallDefaultK();
  let tol: Float = 0.001;
  let i: Int32;

  let runs: array<array<Float>> = CyberfallGoldenRun();
  i = 0;
  while i < ArraySize(runs) {
    let r: array<Float> = runs[i];
    t.CheckV("run" + IntToString(i), CfRunVelocity(CfV(r[0], r[1], r[2]), CfV(r[3], r[4], 0.0), r[5], r[6], CfV(r[7], r[8], 0.0), k), r[9], r[10], r[11], tol);
    i += 1;
  };

  let kicks: array<array<Float>> = CyberfallGoldenKick();
  i = 0;
  while i < ArraySize(kicks) {
    let r: array<Float> = kicks[i];
    t.CheckV("kick" + IntToString(i), CfKickVelocity(CfV(r[0], r[1], r[2]), CfV(r[3], r[4], 0.0), CfV(r[5], r[6], 0.0), k), r[7], r[8], r[9], tol);
    i += 1;
  };

  let entries: array<array<Float>> = CyberfallGoldenEntry();
  i = 0;
  while i < ArraySize(entries) {
    let r: array<Float> = entries[i];
    t.CheckV("entry" + IntToString(i), CfEntryVelocity(CfV(r[0], r[1], r[2]), CfV(r[3], r[4], 0.0), k), r[5], r[6], r[7], tol);
    i += 1;
  };

  let starts: array<array<Float>> = CyberfallGoldenStart();
  i = 0;
  while i < ArraySize(starts) {
    let r: array<Float> = starts[i];
    let s: ref<CfWallState> = new CfWallState();
    s.Reset();
    s.groundedSinceWall = r[0] > 0.5;
    s.timeSinceWall = r[1];
    s.lastNormal = CfV(r[2], r[3], 0.0);
    let ok: Bool = CfStartAllowed(s, CfV(r[4], r[5], r[6]), CfV(r[7], r[8], 0.0), r[9] > 0.5, k);
    t.Check("start" + IntToString(i), ok ? 1.0 : 0.0, r[10], 0.1);
    i += 1;
  };

  let wishes: array<array<Float>> = CyberfallGoldenWish();
  i = 0;
  while i < ArraySize(wishes) {
    let r: array<Float> = wishes[i];
    t.Check("wish" + IntToString(i), Cast<Float>(CfWishAlong(CfV(r[0], r[1], 0.0), CfV(r[2], r[3], 0.0), CfV(r[4], r[5], 0.0))), r[6], 0.1);
    i += 1;
  };

  let scenarios: array<array<array<Float>>> = CyberfallGoldenScenarios();
  let si: Int32 = 0;
  while si < ArraySize(scenarios) {
    let s: array<array<Float>> = scenarios[si];
    let wall: ref<CfWall> = new CfWall();
    wall.Init(CfScaledForTest(k, s[0][3], s[0][4], s[0][5], s[0][6]));
    wall.velocity = CfV(s[0][0], s[0][1], s[0][2]);
    let fi: Int32 = 1;
    while fi < ArraySize(s) {
      let f: array<Float> = s[fi];
      wall.reading.has = f[0] > 0.5;
      wall.reading.normal = CfV(f[1], f[2], f[3]);
      wall.reading.distance = f[4];
      wall.reading.heights = Cast<Int32>(f[5]);
      wall.input.forward = f[6];
      wall.input.right = f[7];
      wall.input.facingX = f[8];
      wall.input.facingY = f[9];
      wall.input.jump = f[10] > 0.5;
      wall.input.crouch = f[11] > 0.5;
      let was: Bool = wall.Running();
      let running: Bool = wall.Step(f[12] > 0.5, f[13]);
      if !running && !was && wall.Ended() != 1 {
        wall.AdvanceAir(f[13]);
      };
      let tag: String = "scn" + IntToString(si) + "/" + IntToString(fi);
      t.CheckV(tag, wall.velocity, f[14], f[15], f[16], 0.002);
      t.Check(tag + ".running", running ? 1.0 : 0.0, f[17], 0.1);
      t.Check(tag + ".ended", Cast<Float>(wall.Ended()), f[18], 0.1);
      t.Check(tag + ".started", wall.Started() ? 1.0 : 0.0, f[19], 0.1);
      fi += 1;
    };
    si += 1;
  };

  let slides: array<array<array<Float>>> = CyberfallGoldenSlides();
  let ci: Int32 = 0;
  while ci < ArraySize(slides) {
    let rows: array<array<Float>> = slides[ci];
    let sl: ref<CfSlide> = new CfSlide();
    sl.Init(k);
    sl.SetScale(k, rows[0][1]);
    let ri: Int32 = 1;
    while ri < ArraySize(rows) {
      let r: array<Float> = rows[ri];
      let tag: String = "slide" + IntToString(ci) + "/" + IntToString(ri);
      let kind: Int32 = Cast<Int32>(r[0]);
      if kind == 0 {
        sl.NoteAir(r[1], r[2], r[3] > 0.5, r[4] > 0.5, r[5] > 0.5, r[6]);
      };
      if kind == 1 {
        sl.Begin(r[1], r[2], r[3], r[4] > 0.5);
      };
      if kind == 2 {
        sl.sprintSpeed = r[1];
      };
      if kind == 3 {
        sl.SetInput(r[1], r[2], r[3], r[4], r[5] > 0.5);
      };
      if kind == 4 {
        let going: Bool = sl.Step(r[1], r[2], r[3], r[4], r[5], r[6], r[7]);
        t.CheckV(tag, sl.velocity, r[8], r[9], r[10], 0.002);
        t.Check(tag + ".going", going ? 1.0 : 0.0, r[11], 0.1);
        t.Check(tag + ".wants", sl.WantsLanding() ? 1.0 : 0.0, r[12], 0.1);
      };
      if kind == 5 {
        sl.End();
      };
      ri += 1;
    };
    ci += 1;
  };

  // ---- pose maths (docs/pose.md) and the turn law
  let pk: ref<CfPoseK> = CfDefaultPoseK();
  t.Check("stride0", CfStride(0.0, pk), 1.10, 0.001);
  t.Check("stride3", CfStride(3.0, pk), 1.26, 0.001);
  t.Check("stride6", CfStride(6.0, pk), 1.62, 0.001);
  t.Check("stride9.4", CfStride(9.4, pk), 2.028, 0.001);
  t.Check("stride20", CfStride(20.0, pk), 2.10, 0.001);
  t.Check("duty1.10", CfDuty(1.10, pk), 0.2909, 0.001);
  t.Check("duty1.26", CfDuty(1.26, pk), 0.2540, 0.001);
  t.Check("duty2.028", CfDuty(2.028, pk), 0.16, 0.001);
  t.Check("advance", CfGaitAdvance(0.9, 0.5, 1.62), 0.0543, 0.001);
  t.CheckV("footPlantStart", CfFootBody(0.0, 1.62, 0.2, pk), 0.324, 0.0, 0.30, 0.001);
  t.CheckV("footSwingMid", CfFootBody(0.6, 1.62, 0.2, pk), 0.0, 0.14, 0.42, 0.001);
  let footBefore: Vector4 = CfFootBody(0.1999, 1.62, 0.2, pk);
  let footAfter: Vector4 = CfFootBody(0.2001, 1.62, 0.2, pk);
  t.Check("footContinuous", footBefore.X, footAfter.X, 0.002);
  t.Check("sideRight", CfWallSide(CfV(-1.0, 0.0, 0.0), CfV(0.0, 1.0, 0.0)), 1.0, 0.001);
  t.Check("aheadFacing", CfWallAhead(CfV(0.0, -1.0, 0.0), CfV(0.0, 1.0, 0.0)), 1.0, 0.001);
  t.CheckV("wallPoint", CfWallPoint(CfV(0.0, 0.0, 0.0), CfV(-1.0, 0.0, 0.0), CfV(0.0, 1.0, 0.0), 0.05, CfV(0.3, 0.0, 0.3), 0.07, pk), 0.38, 0.30, 0.30, 0.001);
  t.CheckV("clampReach", CfClampReach(CfV(0.0, 0.0, 1.0), CfV(0.0, 0.0, -1.0), 0.86), 0.0, 0.0, 0.14, 0.001);
  t.Check("angle90", CfAngleDeg(CfV(1.0, 0.0, 0.0), CfV(0.0, 1.0, 0.0)), 90.0, 0.01);
  t.Check("angle-90", CfAngleDeg(CfV(0.0, 1.0, 0.0), CfV(1.0, 0.0, 0.0)), -90.0, 0.01);
  t.Check("yaw", CyberfallYaw(CfV(0.0, 1.0, 0.0)), 90.0, 0.01);
  // A planted foot holds its world point; targets stay within leg reach; feet never plant on the same frame.
  let gait: ref<CfGait> = new CfGait();
  gait.Reset();
  let wallN: Vector4 = CfV(0.0, 1.0, 0.0);
  let wallT: Vector4 = CfV(1.0, 0.0, 0.0);
  let body: Vector4 = CfV(1.0, 0.0, 0.0);
  let pos: Vector4 = CfV(0.0, 0.0, 0.0);
  let frame: Int32 = 0;
  let plants: Int32 = 0;
  let both: Int32 = 0;
  let far: Int32 = 0;
  let stride: Float = CfStride(9.4, pk);
  let duty: Float = CfDuty(stride, pk);
  while frame < 200 {
    pos = CfV(pos.X + 9.4 / 60.0, 0.0, 0.0);
    gait.phase = CfGaitAdvance(gait.phase, 9.4 / 60.0, stride);
    let lt: Vector4 = CfFootTarget(gait.left, gait.phase, stride, duty, pos, wallN, wallT, body, 0.05, true, pk);
    let rt: Vector4 = CfFootTarget(gait.right, gait.phase, stride, duty, pos, wallN, wallT, body, 0.05, false, pk);
    if gait.left.justPlanted || gait.right.justPlanted {
      plants += 1;
    };
    if gait.left.justPlanted && gait.right.justPlanted {
      both += 1;
    };
    if Vector4.Distance(lt, CfJoint(pos, body, true, pk.hipHalf, pk.hipHeight)) > pk.legReach + 0.001 || Vector4.Distance(rt, CfJoint(pos, body, false, pk.hipHalf, pk.hipHeight)) > pk.legReach + 0.001 {
      far += 1;
    };
    frame += 1;
  };
  t.Check("gaitPlants", Cast<Float>(plants), 16.0, 1.0);
  t.Check("gaitNeverBoth", Cast<Float>(both), 0.0, 0.1);
  t.Check("gaitReach", Cast<Float>(far), 0.0, 0.1);
  // The turn law (Rust reference: o_turn_around golden covers the full run).
  let tk: ref<CyberfallK> = CyberfallDefaultK();
  let brake: Vector4 = CfRunVelocity(CfV(6.0, 0.0, 0.0), CfV(0.0, 1.0, 0.0), 0.0, 1.0 / 60.0, CfV(-1.0, 0.0, 0.0), tk);
  let accel: Vector4 = CfRunVelocity(CfV(1.0, 0.0, 0.0), CfV(0.0, 1.0, 0.0), 0.0, 1.0 / 60.0, CfV(-1.0, 0.0, 0.0), tk);
  t.Check("turnBrake", brake.X, 5.2510, 0.002);
  t.Check("turnAccel", accel.X, 0.3945, 0.002);
  // A pose-mode change mid-run (CfPose.Invalidate) leaves the run pose-free: RunFrame/BeginClip must not re-arm the old Clip
  // wrapper; the next BeginRun takes the new mode. No player here, so only the bookkeeping is checked.
  let ip: ref<CfPose> = new CfPose();
  ip.Init();
  ip.BeginRun(8, false);
  ip.Invalidate(null);
  ip.BeginClip(null, null);
  t.Check("invalidMode", Cast<Float>(ip.mode), 0.0, 0.1);
  t.Check("invalidNoRearm", ip.wrapperOn ? 1.0 : 0.0, 0.0, 0.1);
  ip.BeginRun(9, false);
  t.Check("invalidCleared", ip.invalidated ? 1.0 : 0.0, 0.0, 0.1);
  // Thruster (mode 12): nothing is owned without a player, and an invalidated run can't enter it.
  ip.BeginRun(12, false);
  ip.BeginClip(null, null);
  t.Check("thrNoPlayer", ip.thrOn ? 1.0 : 0.0, 0.0, 0.1);
  ip.Invalidate(null);
  ip.BeginThruster(null, null);
  t.Check("thrInvalid", ip.thrOn || NotEquals(ip.mode, 0) ? 1.0 : 0.0, 0.0, 0.1);

  return "\"pass\":" + IntToString(t.pass) + ",\"fail\":" + IntToString(t.fail) + ",\"first_fail\":\"" + t.first + "\"";
}
