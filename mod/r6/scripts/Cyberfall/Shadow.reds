// Shadow mode: the plugin stays authoritative; the redscript port runs the same step on the same
// inputs and logs `shadow_diff` when the two disagree. Mirrors every state call the plugin gets.

public class CyberfallShadowSystem extends ScriptableSystem {
  private let wall: ref<CfWall>;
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

  // The player's percentages (1.0 is Titanfall), as given to the plugin.
  public final func SetScale(length: Float, speed: Float, kick: Float, tilt: Float) -> Void {
    this.Wall().k = CyberfallDefaultK().Scaled(length, speed, kick, tilt);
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
