// DEV probe for the f1 plan's H2 (/tmp/cf-research/f1/plan.md, E2a/E2b): can a script write of the `playerLocomotion` anim
// feature (native AnimFeature_PlayerMovement, normally written by the engine every frame) win against the native write?
// Off unless the dev flat Cyberfall.locoWriter is 1-5 (dev/harness/cyberfall-harness.yaml; absent in a normal install, so 0).
// The rig changes it live: TweakDB:SetFlat("Cyberfall.locoWriter", 3). Writers, one per value:
//   1  AnimationControllerComponent.ApplyFeature (a QUEUED entity event, V:57605) at the end of every locomotion frame:
//      the redscript twin of E5's CET route
//   2  scriptInterface.SetAnimationParameterFeature (synchronous native, V:236663) BEFORE wrappedMethod in
//      LocomotionEventsTransition.OnUpdate
//   3  the same, AFTER wrappedMethod
//   4  a DelaySystem next-frame callback holding the scriptInterface (vanilla's DelayedAnimFeatureCall pattern, V:537804),
//      re-armed from every locomotion frame
//   5  scriptInterface.SetAnimationParameterFeature at the tail of LocomotionAirEvents.OnUpdate (air frames only: the E2c site)
// Each write is a new feature with SetSpeed(Cyberfall.locoSpeed, default 6) and, when Cyberfall.locoSetVz is true,
// SetVerticalSpeed(Cyberfall.locoVz, default -3). Nothing else: `inAir` and the other fields are Codeware-only (@addField),
// and Cyberfall does not depend on Codeware, so they keep the class defaults.
// E2a readback: Game.CfLocoWriterState(Game.GetPlayer()) returns the values Cyberfall last WROTE and how often each writer
// fired. Not the graph's value: there is no script getter for a native anim feature.

public class CyberfallLocoProbe extends ScriptableSystem {
  public let writer: Int32;
  public let writes: array<Int32>;
  public let lastSpeed: Float;
  public let lastVz: Float;
  public let lastVzSet: Bool;
  public let lastWriter: Int32;
  public let lastOk: Bool;
  public let pending: Bool;

  public static func Get(game: GameInstance) -> ref<CyberfallLocoProbe> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(NameOf<CyberfallLocoProbe>()) as CyberfallLocoProbe;
  }

  // Read once per locomotion frame (the "before" hook), so a live SetFlat takes effect on the next frame.
  public final func Refresh() -> Int32 {
    let w: Int32 = TweakDBInterface.GetInt(t"Cyberfall.locoWriter", 0);
    if w < 0 || w > 5 {
      w = 0;
    };
    this.writer = w;
    return w;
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
    while ArraySize(this.writes) < 6 {
      ArrayPush(this.writes, 0);
    };
    this.writes[which] = this.writes[which] + 1;
    return f;
  }

  public final func WriteSi(which: Int32, si: ref<StateGameScriptInterface>) -> Void {
    this.lastOk = si.SetAnimationParameterFeature(n"playerLocomotion", this.Feature(which));
  }

  public final func WriteQueued(which: Int32, player: ref<GameObject>) -> Void {
    AnimationControllerComponent.ApplyFeature(player, n"playerLocomotion", this.Feature(which));
    this.lastOk = true;
  }

  public final func Arm(si: ref<StateGameScriptInterface>) -> Void {
    if this.pending {
      return;
    };
    let cb: ref<CfLocoWriteNextFrame> = new CfLocoWriteNextFrame();
    cb.probe = this;
    cb.si = si;
    this.pending = true;
    si.GetDelaySystem().DelayCallbackNextFrame(cb);
  }

  public final func Reset() -> Void {
    ArrayClear(this.writes);
    this.lastWriter = 0;
    this.lastSpeed = 0.0;
    this.lastVz = 0.0;
    this.lastVzSet = false;
    this.lastOk = false;
  }

  public final func State() -> String {
    while ArraySize(this.writes) < 6 {
      ArrayPush(this.writes, 0);
    };
    return "writer=" + IntToString(this.writer) + " last=" + IntToString(this.lastWriter) + " ok=" + (this.lastOk ? "true" : "false")
      + " speed=" + FloatToStringPrec(this.lastSpeed, 3) + " vz=" + (this.lastVzSet ? FloatToStringPrec(this.lastVz, 3) : "unset")
      + " writes=" + IntToString(this.writes[1]) + "," + IntToString(this.writes[2]) + "," + IntToString(this.writes[3]) + ","
      + IntToString(this.writes[4]) + "," + IntToString(this.writes[5]);
  }
}

public class CfLocoWriteNextFrame extends DelayCallback {
  public let probe: wref<CyberfallLocoProbe>;
  public let si: ref<StateGameScriptInterface>;

  public func Call() -> Void {
    let p: ref<CyberfallLocoProbe> = this.probe;
    if !IsDefined(p) {
      return;
    };
    p.pending = false;
    if p.writer == 4 && IsDefined(this.si) {
      p.WriteSi(4, this.si);
    };
  }
}

// CET / harness: Game.CfLocoWriterState(Game.GetPlayer()) -> "writer=N last=W ok=B speed=S vz=V writes=n1,n2,n3,n4,n5".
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

// CET / harness: zero the counters before a trial.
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

@wrapMethod(LocomotionEventsTransition)
public func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  let p: ref<CyberfallLocoProbe> = CyberfallLocoProbe.Get(scriptInterface.GetGame());
  let w: Int32 = 0;
  if IsDefined(p) {
    w = p.Refresh();
  };
  if w == 2 {
    p.WriteSi(2, scriptInterface);
  };
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  if w == 1 {
    p.WriteQueued(1, scriptInterface.executionOwner);
  };
  if w == 3 {
    p.WriteSi(3, scriptInterface);
  };
  if w == 4 {
    p.Arm(scriptInterface);
  };
}

@wrapMethod(LocomotionAirEvents)
protected func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  let p: ref<CyberfallLocoProbe> = CyberfallLocoProbe.Get(scriptInterface.GetGame());
  if IsDefined(p) && p.writer == 5 {
    p.WriteSi(5, scriptInterface);
  };
}
