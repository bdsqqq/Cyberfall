// Shadow mode: the plugin stays authoritative; the redscript port runs the same step on the same
// inputs and logs `shadow_diff` when the two disagree. Mirrors every state call the plugin gets.

public class CyberfallShadowSystem extends ScriptableSystem {
  private let wall: ref<CfWall>;
  private let slide: ref<CfSlide>;
  private let slideFrames: Int32;
  private let slideDiffs: Int32;
  private let slideWorst: Float;
  private let frames: Int32;
  private let diffs: Int32;
  private let worst: Float;

  public static func Get(game: GameInstance) -> ref<CyberfallShadowSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(NameOf<CyberfallShadowSystem>()) as CyberfallShadowSystem;
  }

  public final func Wall() -> ref<CfWall> {
    if !IsDefined(this.wall) {
      this.wall = new CfWall();
      this.wall.Init(CyberfallDefaultK());
    };
    return this.wall;
  }

  public final func Slide() -> ref<CfSlide> {
    if !IsDefined(this.slide) {
      this.slide = new CfSlide();
      this.slide.Init(CyberfallDefaultK());
    };
    return this.slide;
  }

  // The player's percentages (1.0 is Titanfall), as given to the plugin.
  public final func SetScale(length: Float, speed: Float, kick: Float, tilt: Float, slideSpeed: Float) -> Void {
    this.Wall().k = CyberfallDefaultK().Scaled(length, speed, kick, tilt);
    this.Slide().SetScale(CyberfallDefaultK(), slideSpeed);
  }

  public final func CompareSlide(vIn: Vector4, ground: Vector4, dt: Float, going: Bool, vOut: Vector4) -> Void {
    let s: ref<CfSlide> = this.Slide();
    let ran: Bool = s.Step(vIn.X, vIn.Y, vIn.Z, ground.X, ground.Y, ground.Z, dt);
    let d: Float = MaxF(AbsF(s.velocity.X - vOut.X), MaxF(AbsF(s.velocity.Y - vOut.Y), AbsF(s.velocity.Z - vOut.Z)));
    this.slideFrames += 1;
    this.slideWorst = MaxF(this.slideWorst, d);
    if d > 0.001 || NotEquals(ran, going) {
      this.slideDiffs += 1;
      if this.slideDiffs <= 30 {
        CyberfallLog("shadow_diff_slide", "\"d\":" + CyberfallF(d) + ",\"plugin\":{\"v\":" + CyberfallVec(vOut) + ",\"going\":" + (going ? "true" : "false")
          + "},\"script\":{\"v\":" + CyberfallVec(s.velocity) + ",\"going\":" + (ran ? "true" : "false") + "},\"v_in\":" + CyberfallVec(vIn) + ",\"dt\":" + CyberfallF(dt));
      };
    };
    if this.slideFrames % 120 == 0 {
      CyberfallLog("shadow_summary_slide", "\"frames\":" + IntToString(this.slideFrames) + ",\"diffs\":" + IntToString(this.slideDiffs) + ",\"worst\":" + CyberfallF(this.slideWorst));
    };
  }

  public final func Compare(game: GameInstance, input: ref<CfInput>, vIn: Vector4, groundClear: Bool, dt: Float, running: Bool, ended: Int32, started: Bool, vOut: Vector4) -> Void {
    let w: ref<CfWall> = this.Wall();
    w.velocity = vIn;
    w.input = input;
    let was: Bool = w.Running();
    let ran: Bool = w.Step(groundClear, dt);
    if !ran && !was && w.Ended() != 1 {
      w.AdvanceAir(dt);
    };
    let d: Float = MaxF(AbsF(w.velocity.X - vOut.X), MaxF(AbsF(w.velocity.Y - vOut.Y), AbsF(w.velocity.Z - vOut.Z)));
    let flags: Bool = NotEquals(ran, running) || w.Ended() != ended || NotEquals(w.Started(), started);
    this.frames += 1;
    this.worst = MaxF(this.worst, d);
    if d > 0.001 || flags {
      this.diffs += 1;
      if this.diffs <= 60 {
        CyberfallLog("shadow_diff", "\"d\":" + CyberfallF(d) + ",\"plugin\":{\"v\":" + CyberfallVec(vOut) + ",\"running\":" + (running ? "true" : "false") + ",\"ended\":" + IntToString(ended) + ",\"started\":" + (started ? "true" : "false")
          + "},\"script\":{\"v\":" + CyberfallVec(w.velocity) + ",\"running\":" + (ran ? "true" : "false") + ",\"ended\":" + IntToString(w.Ended()) + ",\"started\":" + (w.Started() ? "true" : "false") + "},\"v_in\":" + CyberfallVec(vIn) + ",\"dt\":" + CyberfallF(dt));
      };
    };
    if this.frames % 300 == 0 {
      CyberfallLog("shadow_summary", "\"frames\":" + IntToString(this.frames) + ",\"diffs\":" + IntToString(this.diffs) + ",\"worst\":" + CyberfallF(this.worst));
    };
  }
}

public func CyberfallShadowReset(game: GameInstance) -> Void {
  CyberfallShadowSystem.Get(game).Wall().Reset();
}

public func CyberfallShadowGround(game: GameInstance) -> Void {
  CyberfallShadowSystem.Get(game).Wall().TouchedGround();
}

public func CyberfallShadowAirDash(game: GameInstance) -> Void {
  CyberfallShadowSystem.Get(game).Wall().AirDash();
}

public func CyberfallShadowAdvance(game: GameInstance, dt: Float) -> Void {
  CyberfallShadowSystem.Get(game).Wall().AdvanceAir(dt);
}

// The reading the script gave the plugin this frame.
public func CyberfallShadowReading(game: GameInstance, has: Bool, nx: Float, ny: Float, nz: Float, distance: Float, heights: Int32) -> Void {
  let r: ref<CfReading> = CyberfallShadowSystem.Get(game).Wall().reading;
  r.has = has;
  r.normal = CfV(nx, ny, nz);
  r.distance = distance;
  r.heights = heights;
}

public func CyberfallShadowSlideNoteAir(game: GameInstance, vx: Float, vy: Float, pressed: Bool, held: Bool, tap: Bool, dt: Float) -> Void {
  CyberfallShadowSystem.Get(game).Slide().NoteAir(vx, vy, pressed, held, tap, dt);
}

public func CyberfallShadowSlideBegin(game: GameInstance, vx: Float, vy: Float, now: Float, fromLanding: Bool) -> Void {
  CyberfallShadowSystem.Get(game).Slide().Begin(vx, vy, now, fromLanding);
}

public func CyberfallShadowSlideSprint(game: GameInstance, speed: Float) -> Void {
  CyberfallShadowSystem.Get(game).Slide().sprintSpeed = MaxF(speed, 0.0);
}

public func CyberfallShadowSlideInput(game: GameInstance, forward: Float, right: Float, fx: Float, fy: Float, held: Bool) -> Void {
  CyberfallShadowSystem.Get(game).Slide().SetInput(forward, right, fx, fy, held);
}

public func CyberfallShadowSlideEnd(game: GameInstance) -> Void {
  CyberfallShadowSystem.Get(game).Slide().End();
}

public func CyberfallShadowSlideLanded(game: GameInstance) -> Void {
  CyberfallShadowSystem.Get(game).Slide().Landed();
}
