// DEV probe for the f1 plan's H2 (/tmp/cf-research/f1/plan.md, E2a/E2b): can a script write of the `playerLocomotion` anim
// feature (native AnimFeature_PlayerMovement, normally written by the engine every frame) win against the native write?
//
// Two keys, fail closed. A writer runs only while BOTH hold:
//   - the dev flat Cyberfall.locoWriter equals it (dev/harness/cyberfall-harness.yaml; absent in a normal install, so 0), and
//   - the harness armed it with Game.CfLocoWriterArm(player, writer, seconds, setFall) for that player, the arm has not
//     expired (game-side deadline, at most 30 s) and no disarm happened since (each arm/disarm bumps `gen`).
// Scope per writer (checked live every frame, blocked frames counted, not written):
//   1-4  standing probe: the player's own locomotion, on the ground, horizontal speed < 0.5 m/s, no Cyberfall wallrun
//   5    a Running() Cyberfall wallrun in an air frame (the E2c site)
// Writers:
//   1  AnimationControllerComponent.ApplyFeature (a QUEUED entity event, V:57605) at the end of every locomotion frame
//   2  scriptInterface.SetAnimationParameterFeature (synchronous native, V:236663) BEFORE wrappedMethod in
//      LocomotionEventsTransition.OnUpdate
//   3  the same, AFTER wrappedMethod
//   4  a DelaySystem next-frame callback holding the scriptInterface (vanilla's DelayedAnimFeatureCall pattern, V:537804),
//      re-armed from every locomotion frame; the callback re-checks arm, generation and scope before writing, so it
//      cannot fire once after a disarm
//   5  scriptInterface.SetAnimationParameterFeature at the tail of LocomotionAirEvents.OnUpdate; with setFall also the
//      graph float `fall` = 1.0 (SetAnimationParameterFloat; plan: selects fall_loop; the name is UNVERIFIED against the graph)
// Each write is a new feature with SetSpeed(Cyberfall.locoSpeed, default 6) and, when Cyberfall.locoSetVz is true,
// SetVerticalSpeed(Cyberfall.locoVz, default -3). Other fields (inAir, ...) are Codeware-only (@addField) and keep the
// class defaults: "vz unset" means no setter was called, not that the native velocity was preserved.
// Disarm (Game.CfLocoWriterDisarm, or expiry, or a flat change) queues ONE neutral write on the next locomotion frame:
// a fresh feature with the measured horizontal speed and vertical speed, plus `fall` = 0.0 if writer 5 set it. The native
// writer overwrites the feature every frame anyway; the neutral write only covers a held script value. The state string
// reports it as neutral=pending|done. This is not a graph readback: there is no script getter for a native anim feature.
// Readback: Game.CfLocoWriterState(Game.GetPlayer()) ->
//   "writer=W armed=A gen=G flat=F ok=B speed=S vz=V fall=X writes=n1,n2,n3,n4,n5 blocked=K neutral=N expired=E"
// `ok` for writer 1 is submission only (queued event); for 2-5 it is SetAnimationParameterFeature's return.

public class CyberfallLocoProbe extends ScriptableSystem {
  public let writer: Int32;
  public let armedWriter: Int32;
  public let armedPlayer: wref<GameObject>;
  public let deadline: Float;
  public let gen: Int32;
  public let setFall: Bool;
  public let fallSet: Bool;
  public let writes: array<Int32>;
  public let blocked: Int32;
  public let lastSpeed: Float;
  public let lastVz: Float;
  public let lastVzSet: Bool;
  public let lastWriter: Int32;
  public let lastOk: Bool;
  public let pending: Bool;
  public let neutralPending: Bool;
  public let neutralDone: Int32;
  public let expired: Bool;

  public static func Get(game: GameInstance) -> ref<CyberfallLocoProbe> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(NameOf<CyberfallLocoProbe>()) as CyberfallLocoProbe;
  }

  public final func Flat() -> Int32 {
    let w: Int32 = TweakDBInterface.GetInt(t"Cyberfall.locoWriter", 0);
    if w < 0 || w > 5 {
      w = 0;
    };
    return w;
  }

  public final func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance()));
  }

  public final func Arm(player: ref<GameObject>, which: Int32, seconds: Float, fall: Bool) -> Bool {
    this.Disarm();
    if !IsDefined(player) || which < 1 || which > 5 || this.Flat() != which {
      return false;
    };
    if seconds <= 0.0 || seconds > 30.0 {
      seconds = 30.0;
    };
    this.gen += 1;
    this.armedWriter = which;
    this.armedPlayer = player;
    this.deadline = this.Now() + seconds;
    this.setFall = fall && which == 5;
    this.expired = false;
    this.neutralPending = false;
    return true;
  }

  // Idempotent. Bumps gen so an outstanding writer-4 callback is void; queues one neutral write if anything was armed.
  public final func Disarm() -> Void {
    if this.armedWriter != 0 || this.fallSet {
      this.neutralPending = true;
    };
    this.gen += 1;
    this.armedWriter = 0;
    this.writer = 0;
    this.setFall = false;
    this.pending = false;
  }

  // Read once per locomotion frame (the "before" hook): the live writer, 0 unless both keys hold and the arm is current.
  public final func Refresh(owner: ref<GameObject>) -> Int32 {
    let w: Int32 = 0;
    if this.armedWriter != 0 {
      if this.Now() > this.deadline {
        this.expired = true;
        this.Disarm();
      } else {
        if this.Flat() != this.armedWriter {
          this.Disarm();
        } else {
          if IsDefined(owner) && owner == this.armedPlayer {
            w = this.armedWriter;
          };
        };
      };
    };
    this.writer = w;
    return w;
  }

  public final func Live(which: Int32, g: Int32) -> Bool {
    return this.armedWriter == which && this.gen == g && this.Flat() == which && this.Now() <= this.deadline;
  }

  public final func Standing(si: ref<StateGameScriptInterface>) -> Bool {
    if !IsDefined(si) || !si.IsOnGround() {
      return false;
    };
    let sys: ref<CyberfallSystem> = CyberfallSystem.Get(si.GetGame());
    if IsDefined(sys) && sys.Wall().Running() {
      return false;
    };
    let v: Vector4 = DefaultTransition.GetLinearVelocity(si);
    return SqrtF(v.X * v.X + v.Y * v.Y) < 0.5;
  }

  public final func WallRunning(si: ref<StateGameScriptInterface>) -> Bool {
    let sys: ref<CyberfallSystem> = CyberfallSystem.Get(si.GetGame());
    return IsDefined(sys) && sys.Wall().Running();
  }

  public final func Count(which: Int32) -> Void {
    while ArraySize(this.writes) < 6 {
      ArrayPush(this.writes, 0);
    };
    this.writes[which] = this.writes[which] + 1;
  }

  public final func Feature(which: Int32) -> ref<AnimFeature_PlayerMovement> {
    let f: ref<AnimFeature_PlayerMovement> = new AnimFeature_PlayerMovement();
    let speed: Float = TweakDBInterface.GetFloat(t"Cyberfall.locoSpeed", 6.0);
    f.SetSpeed(speed);
    this.lastVzSet = TweakDBInterface.GetBool(t"Cyberfall.locoSetVz", false);
    if this.lastVzSet {
      this.lastVz = TweakDBInterface.GetFloat(t"Cyberfall.locoVz", -3.0);
      f.SetVerticalSpeed(this.lastVz);
    };
    this.lastSpeed = speed;
    this.lastWriter = which;
    this.Count(which);
    return f;
  }

  public final func WriteSi(which: Int32, si: ref<StateGameScriptInterface>) -> Void {
    this.lastOk = si.SetAnimationParameterFeature(n"playerLocomotion", this.Feature(which));
    if which == 5 && this.setFall {
      this.lastOk = si.SetAnimationParameterFloat(n"fall", 1.0) && this.lastOk;
      this.fallSet = true;
    };
  }

  public final func WriteQueued(which: Int32, player: ref<GameObject>) -> Void {
    AnimationControllerComponent.ApplyFeature(player, n"playerLocomotion", this.Feature(which));
    this.lastOk = true;
  }

  // One neutral write after a disarm: measured speeds, `fall` back to 0 when writer 5 set it.
  public final func WriteNeutral(si: ref<StateGameScriptInterface>) -> Void {
    this.neutralPending = false;
    let v: Vector4 = DefaultTransition.GetLinearVelocity(si);
    let f: ref<AnimFeature_PlayerMovement> = new AnimFeature_PlayerMovement();
    f.SetSpeed(SqrtF(v.X * v.X + v.Y * v.Y));
    f.SetVerticalSpeed(v.Z);
    si.SetAnimationParameterFeature(n"playerLocomotion", f);
    if this.fallSet {
      si.SetAnimationParameterFloat(n"fall", 0.0);
      this.fallSet = false;
    };
    this.neutralDone += 1;
  }

  public final func Schedule(si: ref<StateGameScriptInterface>) -> Void {
    if this.pending {
      return;
    };
    let cb: ref<CfLocoWriteNextFrame> = new CfLocoWriteNextFrame();
    cb.probe = this;
    cb.si = si;
    cb.gen = this.gen;
    this.pending = true;
    si.GetDelaySystem().DelayCallbackNextFrame(cb);
  }

  public final func Reset() -> Void {
    ArrayClear(this.writes);
    this.blocked = 0;
    this.lastWriter = 0;
    this.lastSpeed = 0.0;
    this.lastVz = 0.0;
    this.lastVzSet = false;
    this.lastOk = false;
    this.expired = false;
  }

  public final func State() -> String {
    while ArraySize(this.writes) < 6 {
      ArrayPush(this.writes, 0);
    };
    let neutral: String = this.neutralPending ? "pending" : (this.neutralDone > 0 ? "done" : "none");
    return "writer=" + IntToString(this.writer) + " armed=" + IntToString(this.armedWriter) + " gen=" + IntToString(this.gen)
      + " flat=" + IntToString(this.Flat()) + " ok=" + (this.lastOk ? "true" : "false")
      + " speed=" + FloatToStringPrec(this.lastSpeed, 3) + " vz=" + (this.lastVzSet ? FloatToStringPrec(this.lastVz, 3) : "unset")
      + " fall=" + (this.fallSet ? "1" : (this.setFall ? "armed" : "0"))
      + " writes=" + IntToString(this.writes[1]) + "," + IntToString(this.writes[2]) + "," + IntToString(this.writes[3]) + ","
      + IntToString(this.writes[4]) + "," + IntToString(this.writes[5]) + " blocked=" + IntToString(this.blocked)
      + " neutral=" + neutral + " expired=" + (this.expired ? "true" : "false");
  }
}

public class CfLocoWriteNextFrame extends DelayCallback {
  public let probe: wref<CyberfallLocoProbe>;
  public let si: ref<StateGameScriptInterface>;
  public let gen: Int32;

  public func Call() -> Void {
    let p: ref<CyberfallLocoProbe> = this.probe;
    if !IsDefined(p) {
      return;
    };
    if p.gen != this.gen {
      return; // stale: a disarm/re-arm happened since this was queued; the new generation owns `pending`
    };
    p.pending = false;
    if !IsDefined(this.si) || !p.Live(4, this.gen) {
      return;
    };
    if !p.Standing(this.si) {
      p.blocked += 1;
      return;
    };
    p.WriteSi(4, this.si);
  }
}

// CET / harness: Game.CfLocoWriterState(Game.GetPlayer()) -> see the header.
public func CfLocoWriterState(player: ref<PlayerPuppet>) -> String {
  if !IsDefined(player) {
    return "no player";
  };
  let p: ref<CyberfallLocoProbe> = CyberfallLocoProbe.Get(player.GetGame());
  if !IsDefined(p) {
    return "no probe";
  };
  return p.State();
}

// CET / harness: zero the counters before a trial (does not arm or disarm).
public func CfLocoWriterReset(player: ref<PlayerPuppet>) -> String {
  if !IsDefined(player) {
    return "no player";
  };
  let p: ref<CyberfallLocoProbe> = CyberfallLocoProbe.Get(player.GetGame());
  if !IsDefined(p) {
    return "no probe";
  };
  p.Reset();
  return p.State();
}

// CET / harness: arm writer W (needs the flat already set to W) for at most `seconds` (<= 30). Returns "armed ..." or
// "refused ..." (no player, no probe, flat mismatch, bad writer); the counters are zeroed on success.
public func CfLocoWriterArm(player: ref<PlayerPuppet>, which: Int32, seconds: Float, setFall: Bool) -> String {
  if !IsDefined(player) {
    return "refused no player";
  };
  let p: ref<CyberfallLocoProbe> = CyberfallLocoProbe.Get(player.GetGame());
  if !IsDefined(p) {
    return "refused no probe";
  };
  if !p.Arm(player, which, seconds, setFall) {
    return "refused " + p.State();
  };
  p.Reset();
  return "armed " + p.State();
}

// CET / harness: disarm whatever is armed (idempotent) and return the state.
public func CfLocoWriterDisarm(player: ref<PlayerPuppet>) -> String {
  if !IsDefined(player) {
    return "no player";
  };
  let p: ref<CyberfallLocoProbe> = CyberfallLocoProbe.Get(player.GetGame());
  if !IsDefined(p) {
    return "no probe";
  };
  p.Disarm();
  return p.State();
}

@wrapMethod(LocomotionEventsTransition)
public func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  let p: ref<CyberfallLocoProbe> = CyberfallLocoProbe.Get(scriptInterface.GetGame());
  let w: Int32 = 0;
  let owner: ref<GameObject> = scriptInterface.executionOwner;
  if IsDefined(p) {
    w = p.Refresh(owner);
    if w >= 1 && w <= 4 && !p.Standing(scriptInterface) {
      p.blocked += 1;
      w = 0;
    };
    if w == 5 {
      w = 0; // air-tail only
    };
    if w == 0 && p.neutralPending && IsDefined(owner) && owner == p.armedPlayer {
      p.WriteNeutral(scriptInterface);
    };
  };
  if w == 2 {
    p.WriteSi(2, scriptInterface);
  };
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  if w == 1 {
    p.WriteQueued(1, owner);
  };
  if w == 3 {
    p.WriteSi(3, scriptInterface);
  };
  if w == 4 {
    p.Schedule(scriptInterface);
  };
}

@wrapMethod(LocomotionAirEvents)
protected func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  let p: ref<CyberfallLocoProbe> = CyberfallLocoProbe.Get(scriptInterface.GetGame());
  if IsDefined(p) && p.armedWriter == 5 {
    if p.Refresh(scriptInterface.executionOwner) == 5 {
      if p.WallRunning(scriptInterface) {
        p.WriteSi(5, scriptInterface);
      } else {
        p.blocked += 1;
      };
    };
  };
}
