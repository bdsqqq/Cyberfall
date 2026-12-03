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

  return "\"pass\":" + IntToString(t.pass) + ",\"fail\":" + IntToString(t.fail) + ",\"first_fail\":\"" + t.first + "\"";
}
