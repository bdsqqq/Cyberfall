// Pose mode Thruster (CyberfallPoseSetting.Thruster = 13, CfPose mode 12). DEV, f1 H1/E1b; NOT RUN IN GAME.
// Traps the body in the locomotion graph's AirThrusters state for the length of a wallrun, with the dev
// CyberfallThrusterLegs animset (dev/asset-proto-thr, wrapper `cyberfall_thr`) holding the legs at fall_loop frame 0.
// Without that archive installed the wrapper is a no-op and the run shows the stock thruster clips.
// Helpers from dev/asset-proto-thr/Thruster.reds.txt; graph facts in dev/asset-proto-thr/README-thr.md.
//
//   enter : ANY -> AirThrusters on an EDGE of AirThrusterData.state to 1 (0 s blend), so 0 is written first.
//   leave : AirThrusters -> Ground only on event StandEnter (0.20 s). state 0 / event Fall only park the inner machine in
//           thrusters_end; they do not leave. Any-state Jump/DoubleJump/Dodge/... also leave (the kick's DoubleJump does).
//
// Ownership follows the Clip wrappers. CfPose (Pose.reds) holds it: BeginThruster / RearmThruster / EndThruster /
// NoteThrusterHandoff are written in the class there, not as @addMethod (that failed to compile on a script class here).
// CfPose.thrOn is set at run start (BeginClip -> BeginThruster). Every release path ends it through EndThruster (StandEnter,
// state 0, wrapper 0, the delayed wrapper flush, plus Fall/StraightToFall next frame when still airborne and not kicked):
// Release at run end, ground enter, forced exit and the wasRunning frame; Invalidate (mode change mid-run); ZeroWrappers
// (attach, settings: only an owned state); the Tick backstop (counted in pose_leak). An air-state handoff mid-run (jump ->
// fall OnExit, ReleaseKeepHold) does NOT end it, like a ClipHold float: vanilla FallEvents pushes `Fall`, which parks the
// inner machine in thrusters_end, so the next run frame re-sends the 0 -> 1 edge (Cyberfall.thrRearm, default true;
// restarts thrusters_start), and a 0.25 s watchdog (CfThrWatch) ends it if no run frame follows.
// Enter goes through the PSM interface (the path vanilla AirThrustersEvents uses); exits go through the queued player path
// (ApplyFeature / PushEvent), which needs no live interface and so works from Tick, attach and settings too.

// CET / harness: Game.CfThrWrapper(Game.GetPlayer(), true). Through CfWallrunWrapperSet, so the readback sees it. Not owned
// by CfPose: a hand-set wrapper is left alone by the Tick backstop (wrapper-off.sh or CfThrusterRelease clear it).
public func CfThrWrapper(player: ref<PlayerPuppet>, on: Bool) -> Void {
  CfWallrunWrapperSet(player, n"cyberfall_thr", on ? 1.0 : 0.0);
}

// Queued write of AirThrusterData.state (AnimationControllerComponent.ApplyFeature, same as dev/harness/feat.sh).
public func CfThrState(player: ref<PlayerPuppet>, state: Int32) -> Void {
  if !IsDefined(player) {
    return;
  };
  let f: ref<AnimFeature_AirThrusterData> = new AnimFeature_AirThrusterData();
  f.state = state;
  AnimationControllerComponent.ApplyFeature(player, n"AirThrusterData", f);
}

// CET E1a: wrapper (optional) then the 0 -> 1 edge. withWrapper=false is the stock-clip control. Writing 0 and 1 in one
// call may collapse before the graph samples it; the harness writes 0 in an earlier call too (dev/harness/hooks/e1a.sh).
public func CfThrusterEnterOpt(player: ref<PlayerPuppet>, withWrapper: Bool) -> Void {
  if withWrapper {
    CfThrWrapper(player, true);
  };
  CfThrState(player, 0);
  CfThrState(player, 1);
}

public func CfThrusterEnter(player: ref<PlayerPuppet>) -> Void {
  CfThrusterEnterOpt(player, true);
}

// The exit, queued path: StandEnter (the only non-any-state exit), state 0 (re-arms the edge), wrapper 0. airborne: also
// Fall + StraightToFall on the next frame, so Ground -> Jump -> fall instead of a ground gait in the air.
public func CfThrusterExitOpt(player: ref<PlayerPuppet>, airborne: Bool) -> Void {
  CfThrusterExitFrom(player, airborne, false);
}

// fromRun: the next-frame Fall push is skipped when the run that owned the state ended in a kick (CfPose.thrKicked, set by
// CfPose.Kick after the run's Release in the same frame; the kick's DoubleJump owns the graph then) or V is no longer airborne.
public func CfThrusterExitFrom(player: ref<PlayerPuppet>, airborne: Bool, fromRun: Bool) -> Void {
  if !IsDefined(player) {
    return;
  };
  AnimationControllerComponent.PushEvent(player, n"StandEnter");
  CfThrState(player, 0);
  CfThrWrapper(player, false);
  if airborne {
    let cb: ref<CfThrExitFall> = new CfThrExitFall();
    cb.player = player;
    cb.fromRun = fromRun;
    GameInstance.GetDelaySystem(player.GetGame()).DelayCallbackNextFrame(cb);
  };
}

public func CfThrusterExit(player: ref<PlayerPuppet>) -> Void {
  CfThrusterExitOpt(player, false);
}

// CET panic / hook cleanup: end CfPose's ownership if any (logged as cause "cet"), then the full exit regardless.
public func CfThrusterRelease(player: ref<PlayerPuppet>) -> String {
  if !IsDefined(player) {
    return "no player";
  };
  let sys: ref<CyberfallSystem> = CyberfallSystem.Get(player.GetGame());
  let owned: Bool = false;
  if IsDefined(sys) {
    owned = sys.Pose().EndThruster(player, "cet");
  };
  CfThrusterExitOpt(player, false);
  return "thruster released; owned=" + (owned ? "true" : "false");
}

public class CfThrExitFall extends DelayCallback {
  public let player: wref<PlayerPuppet>;
  public let fromRun: Bool;

  public func Call() -> Void {
    let p: ref<PlayerPuppet> = this.player;
    if !IsDefined(p) {
      return;
    };
    // A run's exit: skip when it ended in a kick, or when V landed in the meantime (a wall run ended by touching the ground
    // releases from the air state, before LocomotionGroundEvents clears `airborne`); vanilla's StandEnter owns that landing.
    let sys: ref<CyberfallSystem> = CyberfallSystem.Get(p.GetGame());
    if this.fromRun && IsDefined(sys) && (sys.Pose().thrKicked || !sys.airborne) {
      return;
    };
    AnimationControllerComponent.PushEvent(p, n"Fall");
    AnimationControllerComponent.PushEvent(p, n"StraightToFall");
  }
}

// The PSM-side edge: state 0 then 1 through this frame's interface (vanilla AirThrustersEvents' call). Returns false when
// either write was refused.
public func CfThrEdgeSi(si: ref<StateGameScriptInterface>) -> Bool {
  if !IsDefined(si) {
    return false;
  };
  let f0: ref<AnimFeature_AirThrusterData> = new AnimFeature_AirThrusterData();
  f0.state = 0;
  let ok0: Bool = si.SetAnimationParameterFeature(n"AirThrusterData", f0);
  let f1: ref<AnimFeature_AirThrusterData> = new AnimFeature_AirThrusterData();
  f1.state = 1;
  let ok1: Bool = si.SetAnimationParameterFeature(n"AirThrusterData", f1);
  return ok0 && ok1;
}

public class CfThrWatch extends DelayCallback {
  public let game: GameInstance;
  public let runFrames: Int32;

  public func Call() -> Void {
    let sys: ref<CyberfallSystem> = CyberfallSystem.Get(this.game);
    if !IsDefined(sys) {
      return;
    };
    let pose: ref<CfPose> = sys.Pose();
    if pose.thrOn && pose.thrRunFrames == this.runFrames {
      pose.EndThruster(GetPlayer(this.game), "watch");
    };
  }
}
