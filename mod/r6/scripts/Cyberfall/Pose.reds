// REFERENCE SKETCH (compiles against the 2 Dec script stack; NOT RUN IN GAME).
// Cyberfall body pose, host side: IK targets for the feet and the wall-side hand during a wallrun.
// CfPose is owned by CyberfallSystem. Rule: targets exist only while CfWall is running; every other
// frame of any locomotion state calls Tick, which removes whatever is left.

// A named point of the player's body: slot `slot` of the slot component named `comp` ("slots": hips, left_foot, right_foot,
// camera; "ItemAttachmentSlots": Spine3, LeftArm, RightArm, LeftHand, RightHand, Head). The player has no
// "Item_Attachment_Slot" component, which is what GetSlotComponent() looks for, so v1's lookups never resolved.
public func CfBodySlot(player: ref<PlayerPuppet>, comp: CName, slot: CName, out pos: Vector4) -> Bool {
  let wt: WorldTransform;
  let c: ref<SlotComponent> = player.FindComponentByName(comp) as SlotComponent;
  if !IsDefined(c) || !c.GetSlotTransform(slot, wt) {
    return false;
  };
  pos = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(wt));
  return true;
}

// Skate foot (anatomy-checked, Fable's pivot 2 E1). `hip` is this leg's own hip joint. The leg is held at 0.99 of its length
// (about 16 degrees of knee flexion: never locked, never hyperextended, and the solver's knee wander is small when the leg
// is nearly straight). Wall-side foot: abduction capped at 40 degrees. Far foot: adduction capped at 25 degrees, so it
// hangs under the body instead of reaching across to the wall.
public func CfSkateFoot(hip: Vector4, n: Vector4, t: Vector4, wallSide: Bool, wallOut: Float, leg: Float) -> Vector4 {
  let d: Float = 0.99 * leg;
  let along: Float = wallSide ? 0.20 : -0.15;
  let lateralMax: Float = wallSide ? 0.64 * d : 0.42 * d;
  let lateral: Float = MinF(wallOut, lateralMax);
  let drop: Float = SqrtF(MaxF(d * d - lateral * lateral - along * along, 0.01));
  return CfV(hip.X - n.X * lateral + t.X * along, hip.Y - n.Y * lateral + t.Y * along, hip.Z - drop);
}

// Which pose the player asked for in Mod Settings. Cycle is the test mode: blocks of 6 runs, A B C D.
public enum CyberfallPoseSetting {
  Cycle = 0,
  Off = 1,
  Fall = 2,
  Step = 3,
  Glide = 4,
  Orient = 5,
  Sink = 6,
  Hide = 7,
  SlidePose = 8,
  // Asset route (dev/asset-proto, needs CyberfallWallrunLegs.archive + .archive.xl installed): pose modes 8-11.
  Clip = 9,
  ClipLegs = 10,
  ClipIK = 11,
  ClipHold = 12,
  // Dev (dev/asset-proto-thr, needs CyberfallThrusterLegs.archive + .archive.xl): pose mode 12, ThrusterMode.reds.
  Thruster = 13,
}

// The anim wrappers that gate dev/asset-proto's CyberfallWallrunLegs.archive.xl animsets. cyberfall_wallrun: hips and legs
// held still; cyberfall_wallrun_legs: legs held relative to the vanilla hips (the hips keep their bob). Same event vanilla and
// UTPP use (utpp_body.reds): AnimWrapperWeightSetter queued on the player. Without the archive installed this is a no-op.
public func CfWallrunWrapperKey(legsOnly: Bool) -> CName {
  return legsOnly ? n"cyberfall_wallrun_legs" : n"cyberfall_wallrun";
}

public func CfWallrunWrapperSet(player: ref<PlayerPuppet>, key: CName, value: Float) -> Void {
  if !IsDefined(player) {
    return;
  };
  let evt: ref<AnimWrapperWeightSetter> = new AnimWrapperWeightSetter();
  evt.key = key;
  evt.value = value;
  player.QueueEvent(evt);
  let sys: ref<CyberfallSystem> = CyberfallSystem.Get(player.GetGame());
  if IsDefined(sys) {
    sys.Pose().NoteWrapper(key, value);
  };
}

// Every Cyberfall wrapper to 0 (both wallrun keys and the thruster key). Clearing an already-clear wrapper is harmless.
// Only the key: the thruster graph state itself is left by CfPose.EndThruster (ThrusterMode.reds).
public func CfWallrunWrapperClearAll(player: ref<PlayerPuppet>) -> Void {
  CfWallrunWrapperSet(player, n"cyberfall_wallrun", 0.0);
  CfWallrunWrapperSet(player, n"cyberfall_wallrun_legs", 0.0);
  CfWallrunWrapperSet(player, n"cyberfall_thr", 0.0);
}

// CET console / harness: Game.CfWallrunLegsWrapper(Game.GetPlayer(), true) sets cyberfall_wallrun; false clears both.
public func CfWallrunLegsWrapper(player: ref<PlayerPuppet>, on: Bool) -> Void {
  if on {
    CfWallrunWrapperSet(player, n"cyberfall_wallrun", 1.0);
  } else {
    CfWallrunWrapperClearAll(player);
  };
}

// CET console / harness readback: Game.CfWallrunWrapperState(Game.GetPlayer()). The last value Cyberfall QUEUED for each
// wrapper key (through CfWallrunWrapperSet; raw Lua AnimWrapperWeightSetter events bypass it), plus CfPose's own flags.
// Not the engine's weight: there is no script getter for that, so a lost or overridden event does not show here.
public func CfWallrunWrapperState(player: ref<PlayerPuppet>) -> String {
  if !IsDefined(player) {
    return "no player";
  };
  let sys: ref<CyberfallSystem> = CyberfallSystem.Get(player.GetGame());
  if !IsDefined(sys) {
    return "no system";
  };
  return sys.Pose().WrapperState();
}

// Same for the legs-only variant: Game.CfWallrunLegsOnlyWrapper(Game.GetPlayer(), true).
public func CfWallrunLegsOnlyWrapper(player: ref<PlayerPuppet>, on: Bool) -> Void {
  if on {
    CfWallrunWrapperSet(player, n"cyberfall_wallrun_legs", 1.0);
  } else {
    CfWallrunWrapperClearAll(player);
  };
}

public class CfIkTarget {
  public let evt: ref<IKTargetAddEvent>;
  public let provider: ref<IPositionProvider>;
  public let chain: CName;
  public let bornFrame: Int32;
}

public func CyberfallSlotPos(player: ref<PlayerPuppet>, slot: CName, out pos: Vector4) -> Bool {
  let wt: WorldTransform;
  let comp: ref<SlotComponent> = player.GetSlotComponent();
  if !IsDefined(comp) || !comp.GetSlotTransform(slot, wt) {
    return false;
  };
  pos = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(wt));
  return true;
}

// The on-screen name of a pose mode (Cycle builds): A-H for 0-7, then the asset-route modes by name.
public func CfPoseModeName(mode: Int32) -> String {
  if mode == 8 {
    return "CLIP";
  };
  if mode == 9 {
    return "CLIP LEGS";
  };
  if mode == 10 {
    return "CLIP IK";
  };
  if mode == 11 {
    return "CLIP HOLD";
  };
  if mode == 12 {
    return "THRUSTER";
  };
  return mode == 0 ? "A" : (mode == 1 ? "B" : (mode == 2 ? "C" : (mode == 3 ? "D" : (mode == 4 ? "E" : (mode == 5 ? "F" : (mode == 6 ? "G" : "H"))))));
}

// Test builds only: names the pose a run used, so the player can say which one looked right.
public func CyberfallScreenLabel(game: GameInstance, text: String) -> Void {
  let msg: SimpleScreenMessage;
  msg.isShown = true;
  msg.isInstant = true;
  msg.duration = 1.5;
  msg.message = text;
  msg.type = SimpleMessageType.Neutral;
  GameInstance.GetBlackboardSystem(game).Get(GetAllBlackboardDefs().UI_Notifications).SetVariant(GetAllBlackboardDefs().UI_Notifications.OnscreenMessage, ToVariant(msg), true);
}

// Horizontal unit vector the camera looks along, or `fallback` when it looks straight up or down.
public func CyberfallCameraFlat(scriptInterface: ref<StateGameScriptInterface>, fallback: Vector4) -> Vector4 {
  let fwd: Vector4 = Transform.GetForward(scriptInterface.GetCameraWorldTransform());
  if CfFlatLen(fwd) < 0.2 {
    return fallback;
  };
  return CfNormOr(CfFlat(fwd), fallback);
}

// Signed angle from a to b about +Z, degrees, -180..180.
public func CfAngleDeg(a: Vector4, b: Vector4) -> Float {
  return Rad2Deg(AtanF(a.X * b.Y - a.Y * b.X, a.X * b.X + a.Y * b.Y));
}

public func CyberfallHandsFree(scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  // Test rig only (dev/harness/cyberfall-harness.yaml): the rig's save has Gorilla Arms drawn, so hands are never free.
  if TweakDBInterface.GetBool(t"Cyberfall.forceHands", false) {
    return true;
  };
  let psm: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
  let bb: ref<IBlackboard> = scriptInterface.localBlackboard;
  return !DefaultTransition.HasRightWeaponEquipped(scriptInterface) && !DefaultTransition.HasLeftWeaponEquipped(scriptInterface)
      && bb.GetInt(psm.LeftHandCyberware) == 0 && bb.GetInt(psm.CombatGadget) == 0 && bb.GetInt(psm.Consumable) == 0
      && !bb.GetBool(psm.Carrying);
}

// Median of a list, and of its last third (a run's tail). -1 when empty.
public func CfSortedCopy(a: array<Float>) -> array<Float> {
  let out: array<Float>;
  let i: Int32 = 0;
  while i < ArraySize(a) {
    ArrayPush(out, a[i]);
    let j: Int32 = ArraySize(out) - 1;
    while j > 0 && out[j - 1] > out[j] {
      let tmp: Float = out[j];
      out[j] = out[j - 1];
      out[j - 1] = tmp;
      j -= 1;
    };
    i += 1;
  };
  return out;
}

public func CfMedianFrom(a: array<Float>, from: Int32) -> Float {
  let part: array<Float>;
  let i: Int32 = from;
  while i < ArraySize(a) {
    ArrayPush(part, a[i]);
    i += 1;
  };
  if ArraySize(part) == 0 {
    return -1.0;
  };
  let sorted: array<Float> = CfSortedCopy(part);
  return sorted[ArraySize(sorted) / 2];
}

public func CfMaxOf(a: array<Float>) -> Float {
  let m: Float = -1.0;
  let i: Int32 = 0;
  while i < ArraySize(a) {
    m = MaxF(m, a[i]);
    i += 1;
  };
  return m;
}

public func CyberfallYaw(v: Vector4) -> Float {
  return Rad2Deg(AtanF(v.Y, v.X));
}

// True when the camera looks along the ground, so its heading is a usable stick frame.
public func CyberfallCameraIsFlat(scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  return CfFlatLen(Transform.GetForward(scriptInterface.GetCameraWorldTransform())) >= 0.2;
}

// Removes targets that were too young to remove when their run ended (see CfPose.Drop).
public class CfPoseFlush extends DelayCallback {
  public let game: GameInstance;

  public func Call() -> Void {
    let sys: ref<CyberfallSystem> = CyberfallSystem.Get(this.game);
    if IsDefined(sys) {
      sys.Pose().Flush(GetPlayer(this.game));
    };
  }
}

public class CfPose {
  public let k: ref<CfPoseK>;
  public let gait: ref<CfGait>;
  // 0 off, 1 fall pose only, 2 step (a new fixed target per step), 3 glide (targets that follow V), 4 orient, 5 sink, 6 hide,
  // 7 slide pose, 8 clip (wrapper cyberfall_wallrun + hand), 9 clip legs (cyberfall_wallrun_legs + hand), 10 clip + skate feet
  // + hand, 11 clip hold (slide float held from jump entry + hand), 12 thruster (AirThrusters state + cyberfall_thr + hand).
  public let mode: Int32;
  public let frame: Int32;
  public let lastRunFrame: Int32;
  public let leftFoot: ref<CfIkTarget>;
  public let rightFoot: ref<CfIkTarget>;
  public let hand: ref<CfIkTarget>;
  public let handRight: Bool;
  public let pending: array<ref<CfIkTarget>>;
  public let lastGap: Float;
  // This run.
  public let adds: Int32;
  public let removes: Int32;
  public let deferred: Int32;
  public let apiFails: Int32;
  public let asserted: Bool;
  // True while the hover feature (HoverJumpData.state 1) is on for the graph; Release sends state 2, which exits it.
  public let sigOn: Bool;
  // Mode G: V's visible leg meshes (pants and shoe garments, thighs, calves, feet, base body) are switched off for the run.
  public let legsHidden: Bool;
  // Mode H (7): the graph's own Slide pose (event Slide + float variable slide = 1) under the pinned feet.
  public let slideOn: Bool;
  public let antUntil: Int32;
  public let lastSI: ref<StateGameScriptInterface>;
  // Modes 8-10 (Clip, ClipLegs, ClipIK): an anim wrapper is set for the run; every release clears it, and the delayed flush
  // clears it once more (wrapperFlush) in case the first clear raced a state change.
  public let wrapperOn: Bool;
  public let wrapperFlush: Bool;
  // Mode 11 (ClipHold): the graph's slide float held from jump entry until the run ends or the flight does. Owned separately
  // from mode 7's slideOn; see StartHold / KeepHold / EndHold.
  public let holdOn: Bool;
  public let holdRan: Bool;
  public let holdAir: Float;
  public let holdLastFrame: Int32;
  public let holdSI: ref<StateGameScriptInterface>;
  // A zero write of the slide float that could not be delivered (no interface, or the call failed): retried through the next
  // current interface (KeepHold, StartHold, RetryHoldZero from the ground update).
  public let holdZeroPending: Bool;
  // The last value queued for each wrapper key by CfWallrunWrapperSet (any caller), for the readback. Not the engine's weight.
  public let wrapperQueued: Float;
  public let wrapperLegsQueued: Float;
  public let thrQueued: Float;
  // Mode 12 (Thruster, ThrusterMode.reds): the graph is held in AirThrusters for the run. thrOn: owned (entered by BeginThruster,
  // ended only by EndThruster). thrHandoff: an air-state OnExit kept it (re-arm the edge on the next run frame). thrRunFrames
  // counts mode-12 run frames for the handoff watchdog (CfThrWatch). thrKicked: the run ended in a kick, so the airborne exit
  // skips its Fall/StraightToFall (the kick's DoubleJump owns the graph).
  public let thrOn: Bool;
  public let thrHandoff: Bool;
  public let thrRunFrames: Int32;
  public let thrKicked: Bool;
  public let thrEnters: Int32;
  public let thrRearms: Int32;
  // Set when the pose setting changed during a run: the run keeps going with mode 0 (no pose) until the next BeginRun, so
  // RunFrame cannot re-arm the old mode's wrapper. Logged in the run_end summary.
  public let invalidated: Bool;
  // Both wrapper keys are zeroed once per CfPose (a new session builds a new CyberfallSystem) on the first Tick with a player,
  // and on player attach (CyberfallSystem.OnPlayerAttach), whether or not Cyberfall set them.
  public let sessionCleared: Bool;
  public let legMeshes: array<ref<IComponent>>;
  public let orientOn: Bool = true;
  public let axisT: Vector4;
  public let axisN: Vector4;
  public let sigAdds: Int32;
  public let sampling: Bool;
  public let runTime: Float;
  public let dist: Float;
  public let handFrames: Int32;
  public let feetFrames: Int32;
  public let handSide: Int32;
  public let idMin: Int32;
  public let idMax: Int32;
  public let errs: array<Float>;
  public let handErrs: array<Float>;
  public let swapTimes: array<Float>;
  public let swapSign: Int32;
  public let fa: array<Float>;
  public let sec: array<Int32>;
  public let turns: Int32;
  public let turnStart: Float;
  public let turnSeconds: Float;
  public let runSign: Int32;
  public let camBodyMax: Float;
  public let slotsOk: Bool;
  // The whole session.
  public let sAdds: Int32;
  public let sRemoves: Int32;

  public final func Init() -> Void {
    this.k = CfDefaultPoseK();
    this.gait = new CfGait();
    this.gait.Reset();
    this.BeginRun(0, false);
  }

  public final func Live() -> Int32 {
    let n: Int32 = 0;
    if IsDefined(this.leftFoot) {
      n += 1;
    };
    if IsDefined(this.rightFoot) {
      n += 1;
    };
    if IsDefined(this.hand) {
      n += 1;
    };
    return n;
  }

  public final func BeginRun(mode: Int32, sampling: Bool) -> Void {
    this.mode = mode;
    this.invalidated = false;
    this.thrKicked = false;
    this.thrRearms = 0;
    this.k = mode >= 2 ? CfSlowPoseK() : CfDefaultPoseK();
    this.sampling = sampling;
    this.gait.Reset();
    this.adds = 0;
    this.removes = 0;
    this.deferred = 0;
    this.apiFails = 0;
    this.asserted = false;
    this.sigOn = false;
    this.runTime = 0.0;
    this.dist = 0.0;
    this.handFrames = 0;
    this.feetFrames = 0;
    this.handSide = 0;
    this.idMin = 1000000;
    this.idMax = -1;
    ArrayClear(this.errs);
    ArrayClear(this.handErrs);
    ArrayClear(this.swapTimes);
    ArrayClear(this.fa);
    ArrayClear(this.sec);
    ArrayPush(this.sec, 0);
    ArrayPush(this.sec, 0);
    ArrayPush(this.sec, 0);
    ArrayPush(this.sec, 0);
    this.swapSign = 0;
    this.turns = 0;
    this.turnStart = -1.0;
    this.turnSeconds = -1.0;
    this.runSign = 0;
    this.camBodyMax = 0.0;
    this.slotsOk = false;
  }

  private final func Fail(call: String) -> Void {
    this.apiFails += 1;
    if this.apiFails == 1 {
      CyberfallLog("pose_api", "\"call\":\"" + call + "\",\"mode\":" + IntToString(this.mode));
    };
  }

  private final func Add(player: ref<PlayerPuppet>, chain: CName, world: Vector4, tIn: Float, tOut: Float) -> ref<CfIkTarget> {
    let target: ref<CfIkTarget> = new CfIkTarget();
    let evt: ref<IKTargetAddEvent> = new IKTargetAddEvent();
    evt.bodyPart = chain;
    if this.mode >= 2 {
      // Follows V; the offset is rewritten every run frame. If the offset were ignored the target
      // would sit at V's own origin, never left behind in the world.
      target.provider = IPositionProvider.CreateEntityPositionProvider(player);
      target.provider.SetWorldOffset(world - player.GetWorldPosition());
      evt.targetPositionProvider = target.provider;
    } else {
      evt.SetStaticTarget(world);
    };
    evt.request.weightPosition = 1.0;
    evt.request.weightOrientation = 0.0;
    if this.mode >= 2 && (Equals(chain, n"ikLeftArm") || Equals(chain, n"ikRightArm")) {
      // Hand orientation, OFF by default (variant 0). Anatomy: a hand on a wall beside V has the forearm pointing at the wall
      // and the fingers up; a palm facing the wall with the forearm pointing forward needs ~180 degrees of supination (limit ~90),
      // so the fingers must NOT point along the run. Variants test the four axis assignments of BuildFromDirectionVector.
      let variant: Int32 = TweakDBInterface.GetInt(t"Cyberfall.handVariant", 0);
      if variant > 0 {
        let toWall: Vector4 = CfScale(this.axisN, -1.0);
        let up: Vector4 = new Vector4(0.0, 0.0, 1.0, 0.0);
        let dir: Vector4 = toWall;
        let upv: Vector4 = up;
        if variant == 2 {
          dir = this.axisN;
        };
        if variant == 3 {
          dir = up;
          upv = toWall;
        };
        if variant == 4 {
          dir = up;
          upv = this.axisN;
        };
        evt.SetStaticOrientationTarget(Matrix.ToQuat(Matrix.BuildFromDirectionVector(dir, upv)));
        evt.request.weightOrientation = 1.0;
      };
    };
    if (this.mode == 4) && this.orientOn && (Equals(chain, n"ikLeftLeg") || Equals(chain, n"ikRightLeg")) {
      // Sole toward the wall: toes along the run, the foot's up rolled 35 degrees from vertical toward the wall's normal.
      evt.SetStaticOrientationTarget(Quaternion.BuildFromDirectionVector(new Vector4(this.axisT.X, this.axisT.Y, 0.0, 0.0), new Vector4(this.axisN.X * 0.5736, this.axisN.Y * 0.5736, 0.8192, 0.0)));
      evt.request.weightOrientation = 1.0;
    };
    evt.request.transitionIn = tIn;
    evt.request.transitionOut = tOut;
    evt.request.priority = -100;
    player.QueueEvent(evt);
    target.evt = evt;
    target.chain = chain;
    target.bornFrame = this.frame;
    this.adds += 1;
    this.sAdds += 1;
    return target;
  }

  private final func Remove(player: ref<PlayerPuppet>, target: ref<CfIkTarget>) -> Void {
    let id: Int32 = target.evt.outIKTargetRef.id;
    this.idMin = Min(this.idMin, id);
    this.idMax = Max(this.idMax, id);
    IKTargetRemoveEvent.QueueRemoveIkTargetRemoveEvent(player, target.evt);
    this.removes += 1;
    this.sRemoves += 1;
  }

  // The engine writes the handle into the add event when it handles it, so a target younger than
  // two frames is parked and removed later by Tick or Flush.
  private final func Drop(player: ref<PlayerPuppet>, target: ref<CfIkTarget>) -> Void {
    if !IsDefined(target) {
      return;
    };
    if this.frame - target.bornFrame < 2 {
      ArrayPush(this.pending, target);
      this.deferred += 1;
      return;
    };
    this.Remove(player, target);
  }

  private final func Move(player: ref<PlayerPuppet>, target: ref<CfIkTarget>, world: Vector4) -> Void {
    if IsDefined(target) && IsDefined(target.provider) {
      target.provider.SetWorldOffset(world - player.GetWorldPosition());
    };
  }

  // The graph's own hover pose: HoverJumpData.state 1 enters `HoverJump` from any state (thrusters_start, then
  // thrusters_loop), independent of speed. State 2 leaves it through thrusters_end back to ground locomotion.
  // (Read from the player's animgraph; the first game run is the proof.)
  private final func SendHover(player: ref<PlayerPuppet>, state: Int32) -> Void {
    let feature: ref<AnimFeature_HoverJumpData> = new AnimFeature_HoverJumpData();
    feature.state = state;
    AnimationControllerComponent.ApplyFeature(player, n"HoverJumpData", feature);
    if state == 1 {
      this.sigOn = true;
      this.sigAdds += 1;
    } else {
      this.sigOn = false;
    };
  }

  // Per-frame run bookkeeping for the log: sector counts, turn timing, camera against body.
  public final func Track(dt: Float, sector: Int32, camVsBody: Float, runDot: Float) -> Void {
    this.runTime += dt;
    this.sec[sector] = this.sec[sector] + 1;
    this.camBodyMax = MaxF(this.camBodyMax, AbsF(camVsBody));
    if sector == 2 && this.turnStart < 0.0 {
      this.turnStart = this.runTime;
    };
    if AbsF(runDot) > 1.0 {
      let sign: Int32 = runDot > 0.0 ? 1 : -1;
      if this.runSign != 0 && sign != this.runSign {
        this.turns += 1;
        if this.turnStart >= 0.0 && this.turnSeconds < 0.0 {
          this.turnSeconds = this.runTime - this.turnStart;
        };
      };
      this.runSign = sign;
    };
  }

  public final func Gap(has: Bool, distance: Float) -> Float {
    if has {
      this.lastGap = ClampF(distance, 0.0, 0.30);
    };
    return this.lastGap;
  }

  // Every frame of a wallrun, after the controller stepped. `along` is the speed along the wall.
  public final func RunFrame(player: ref<PlayerPuppet>, scriptInterface: ref<StateGameScriptInterface>, p: Vector4, n: Vector4, t: Vector4, f: Vector4, gap: Float, along: Float, dt: Float, handsFree: Bool) -> Void {
    this.lastRunFrame = this.frame;
    this.dist += AbsF(along) * dt;
    if this.mode >= 8 && this.mode <= 10 && !this.wrapperOn && !this.invalidated {
      // An air-state change mid-run (jump -> fall) goes through OnExit's release, which clears the wrapper: set it again.
      this.BeginClip(player, scriptInterface);
    };
    if this.mode == 12 && !this.invalidated {
      this.thrRunFrames += 1;
      if this.thrOn {
        this.RearmThruster(scriptInterface);
      } else {
        this.BeginThruster(player, scriptInterface);
      };
    };
    if this.mode == 0 || this.runTime < this.k.engageDelay {
      return;
    };
    if this.mode == 6 && !this.legsHidden {
      this.HideLegs(player);
    };
    this.lastSI = scriptInterface;
    this.antUntil = this.frame + 30;
    if this.mode == 7 && !this.slideOn {
      this.slideOn = true;
      if !scriptInterface.PushAnimationEvent(n"Slide") {
        this.Fail("PushAnimationEvent:Slide");
      };
      if !scriptInterface.SetAnimationParameterFloat(n"slide", 1.0) {
        this.Fail("SetAnimationParameterFloat:slide");
      };
    };
    if !this.asserted {
      this.asserted = true;
      if this.mode == 1 {
        this.SendHover(player, 1);
      };
    };
    if this.mode == 1 {
      return;
    };
    this.axisT = t;
    this.axisN = n;
    if this.mode == 6 || this.mode == 8 || this.mode == 9 || this.mode == 11 || this.mode == 12 {
      // Hide mode keeps the wall hand (the player's favourite part): no feet, only the arm target. The clip modes (8 Clip,
      // 9 ClipLegs, 11 ClipHold, 12 Thruster) do the same, so the legs show the clip (or the held slide float) alone.
      this.HandFrame(player, p, n, t, f, gap, handsFree);
      return;
    };
    let stride: Float = CfStride(along, this.k);
    let duty: Float = CfDuty(stride, this.k);
    this.gait.phase = CfGaitAdvance(this.gait.phase, along * dt, stride);
    this.axisT = t;
    this.axisN = n;
    let lt: Vector4 = CfFootTarget(this.gait.left, this.gait.phase, stride, duty, p, n, t, f, gap, true, this.k);
    let rt: Vector4 = CfFootTarget(this.gait.right, this.gait.phase, stride, duty, p, n, t, f, gap, false, this.k);
    if this.mode == 3 || this.mode == 7 || this.mode == 10 {
      // Skate: no gait. The wall-side foot leads and sits low, the other trails higher; both fixed relative to V.
      let nearRight: Bool = CfWallSide(n, f) > 0.0;
      let hipsAt: Vector4;
      if !CfBodySlot(player, n"slots", n"hips", hipsAt) {
        hipsAt = CfJoint(p, f, true, 0.0, this.k.hipHeight);
      };
      let rgt: Vector4 = CfBodyRight(f);
      let hipL: Vector4 = CfV(hipsAt.X - rgt.X * this.k.hipHalf, hipsAt.Y - rgt.Y * this.k.hipHalf, hipsAt.Z);
      let hipR: Vector4 = CfV(hipsAt.X + rgt.X * this.k.hipHalf, hipsAt.Y + rgt.Y * this.k.hipHalf, hipsAt.Z);
      let planeOffset: Float = this.k.capsuleRadius + gap - this.k.footClear;
      // Distance from each hip joint to the foot's wall plane, along the wall normal (the hip sits off V's origin).
      let wallOutL: Float = MaxF(planeOffset + CfDot(CfSub(hipL, p), n), 0.0);
      let wallOutR: Float = MaxF(planeOffset + CfDot(CfSub(hipR, p), n), 0.0);
      lt = CfSkateFoot(hipL, n, t, !nearRight, wallOutL, 0.90);
      rt = CfSkateFoot(hipR, n, t, nearRight, wallOutR, 0.90);
    };
    if this.gait.left.justPlanted || this.gait.right.justPlanted {
      this.gait.steps += 1;
    };
    if CfWallAhead(n, f) < this.k.behindDot {
      // V's back is to the wall: no feet on it.
      this.Drop(player, this.leftFoot);
      this.leftFoot = null;
      this.Drop(player, this.rightFoot);
      this.rightFoot = null;
    } else {
      this.feetFrames += 1;
      if this.mode >= 2 {
        if !IsDefined(this.leftFoot) {
          this.leftFoot = this.Add(player, n"ikLeftLeg", lt, 0.10, 0.15);
          this.rightFoot = this.Add(player, n"ikRightLeg", rt, 0.10, 0.15);
        };
        this.Move(player, this.leftFoot, lt);
        this.Move(player, this.rightFoot, rt);
      } else {
        this.leftFoot = this.StepFoot(player, this.gait.left, this.leftFoot, n"ikLeftLeg", lt);
        this.rightFoot = this.StepFoot(player, this.gait.right, this.rightFoot, n"ikRightLeg", rt);
      };
    };
    this.HandFrame(player, p, n, t, f, gap, handsFree);
    this.Measure(player, p, n, t, lt, rt);
  }

  private final func StepFoot(player: ref<PlayerPuppet>, foot: ref<CfFoot>, target: ref<CfIkTarget>, chain: CName, world: Vector4) -> ref<CfIkTarget> {
    if foot.justPlanted {
      this.Drop(player, target);
      return this.Add(player, chain, world, 0.06, 0.10);
    };
    if foot.justLifted {
      this.Drop(player, target);
      return null;
    };
    return target;
  }

  private final func HandFrame(player: ref<PlayerPuppet>, p: Vector4, n: Vector4, t: Vector4, f: Vector4, gap: Float, handsFree: Bool) -> Void {
    let side: Float = CfWallSide(n, f);
    let right: Bool = side > 0.0;
    let point: Vector4 = CfHandPoint(p, n, t, f, gap, this.k);
    let shoulder: Vector4 = CfJoint(p, f, !right, this.k.shoulderHalf, this.k.shoulderHeight);
    let reach: Float = Vector4.Distance(shoulder, point);
    // Anatomy gate (docs/method.md): a target past 0.90 of the arm length means a nearly locked elbow; drop the hand instead.
    let keep: Bool = handsFree && reach <= MinF(this.k.armReach, 0.50) && AbsF(side) >= this.k.sideOff;
    let planted: Bool = this.gait.left.justPlanted || this.gait.right.justPlanted;
    if IsDefined(this.hand) && (!keep || NotEquals(right, this.handRight)) {
      this.Drop(player, this.hand);
      this.hand = null;
      return;
    };
    if !IsDefined(this.hand) {
      if keep && AbsF(side) >= this.k.sideOn && (this.mode >= 2 || planted) {
        this.handRight = right;
        this.handSide = right ? 1 : -1;
        this.hand = this.Add(player, right ? n"ikRightArm" : n"ikLeftArm", point, 0.12, 0.15);
      };
    } else {
      if this.mode >= 2 {
        this.Move(player, this.hand, point);
      } else {
        if planted {
          this.Drop(player, this.hand);
          this.hand = this.Add(player, right ? n"ikRightArm" : n"ikLeftArm", point, 0.06, 0.10);
        };
      };
    };
    if IsDefined(this.hand) {
      this.handFrames += 1;
      let slot: Vector4;
      if CyberfallSlotPos(player, this.handRight ? n"RightHand" : n"LeftHand", slot) {
        ArrayPush(this.handErrs, Vector4.Distance(slot, point));
      };
    };
  }

  // Test build: what the feet actually do, read from the body's own slots. Silent when the slots do not resolve.
  private final func Measure(player: ref<PlayerPuppet>, p: Vector4, n: Vector4, t: Vector4, lt: Vector4, rt: Vector4) -> Void {
    let ls: Vector4;
    let rs: Vector4;
    if !CyberfallSlotPos(player, n"LeftFoot", ls) || !CyberfallSlotPos(player, n"RightFoot", rs) {
      return;
    };
    this.slotsOk = true;
    if this.gait.left.planted {
      ArrayPush(this.errs, Vector4.Distance(ls, lt));
    };
    if this.gait.right.planted {
      ArrayPush(this.errs, Vector4.Distance(rs, rt));
    };
    let diff: Float = CfDot(CfSub(ls, rs), t);
    if AbsF(diff) > 0.02 {
      let sign: Int32 = diff > 0.0 ? 1 : -1;
      if this.swapSign != 0 && sign != this.swapSign {
        ArrayPush(this.swapTimes, this.runTime);
      };
      this.swapSign = sign;
    };
    ArrayPush(this.fa, CfDot(CfSub(ls, p), t));
    if this.sampling && this.frame % 6 == 0 {
      let dl: Vector4 = CfSub(ls, p);
      let dr: Vector4 = CfSub(rs, p);
      let tl: Vector4 = CfSub(lt, p);
      let tr: Vector4 = CfSub(rt, p);
      CyberfallLog("pose_sample", "\"mode\":" + IntToString(this.mode) + ",\"ph\":" + CyberfallF(this.gait.phase)
        + ",\"l_slot\":" + CyberfallVec(new Vector4(CfDot(dl, t), CfDot(dl, n), dl.Z, 0.0)) + ",\"l_tgt\":" + CyberfallVec(new Vector4(CfDot(tl, t), CfDot(tl, n), tl.Z, 0.0))
        + ",\"r_slot\":" + CyberfallVec(new Vector4(CfDot(dr, t), CfDot(dr, n), dr.Z, 0.0)) + ",\"r_tgt\":" + CyberfallVec(new Vector4(CfDot(tr, t), CfDot(tr, n), tr.Z, 0.0))
        + ",\"l_planted\":" + (this.gait.left.planted ? "true" : "false") + ",\"r_planted\":" + (this.gait.right.planted ? "true" : "false"));
    };
  }

  // The kick: the body gets the double jump push-off. Returns whether the call succeeded.
  public final func Kick(scriptInterface: ref<StateGameScriptInterface>) -> Void {
    if this.mode < 1 {
      return;
    };
    // Called after the run's Release: a thruster exit queued Fall/StraightToFall for the next frame; the kick's DoubleJump wins.
    this.thrKicked = true;
    CyberfallLog("pose_kick", "\"ok\":" + (scriptInterface.PushAnimationEvent(n"DoubleJump") ? "true" : "false") + ",\"mode\":" + IntToString(this.mode));
  }

  private final func IsLegMesh(name: String) -> Bool {
    if StrFindFirst(name, "shadow") >= 0 {
      return false;
    };
    return StrBeginsWith(name, "l1_") || StrBeginsWith(name, "s1_") || Equals(name, "thighs") || Equals(name, "calves")
        || Equals(name, "feet") || Equals(name, "t0_000_pwa_base__full") || Equals(name, "t0_000_pwa_base__full_seamfix")
        || Equals(name, "t0_000_pma_base__full") || Equals(name, "t0_000_pma_base__full_seamfix")
        || StrBeginsWith(name, "t0_000_pwa_fpp__torso") || StrBeginsWith(name, "t0_000_pma_fpp__torso");
  // The first-person torso garment also draws the legs (found by bisecting the player's meshes on the rig).
  }

  public final func HideLegs(player: ref<PlayerPuppet>) -> Void {
    if this.legsHidden || !IsDefined(player) {
      return;
    };
    ArrayClear(this.legMeshes);
    let comps: array<ref<IComponent>> = player.GetComponents();
    for comp in comps {
      if this.IsLegMesh(NameToString(comp.GetName())) && comp.IsEnabled() {
        comp.Toggle(false);
        ArrayPush(this.legMeshes, comp);
      };
    };
    this.legsHidden = true;
  }

  public final func ShowLegs() -> Void {
    if !this.legsHidden {
      return;
    };
    for comp in this.legMeshes {
      if IsDefined(comp) {
        comp.Toggle(true);
      };
    };
    ArrayClear(this.legMeshes);
    this.legsHidden = false;
  }

  // Mode H: start the slide stance while V is still approaching a wall (a wall within 1.2 m ahead or beside), so its
  // start clip is over by the time the run begins. Cleared by Release, or by Tick when no wall shows up for 0.5 s.
  public final func Anticipate(scriptInterface: ref<StateGameScriptInterface>, hasWall: Bool, distance: Float) -> Void {
    if !hasWall || distance > 1.2 || this.slideOn {
      if this.slideOn && hasWall && distance <= 1.2 {
        this.antUntil = this.frame + 30;
      };
      return;
    };
    this.lastSI = scriptInterface;
    this.slideOn = true;
    this.antUntil = this.frame + 30;
    scriptInterface.PushAnimationEvent(n"Slide");
    scriptInterface.SetAnimationParameterFloat(n"slide", 1.0);
  }

  // Modes 8-10: set the run's anim wrapper. Mode 11: start the slide-float hold if the jump did not (a run entered from a
  // fall or a double jump). Called right after BeginRun, at wall contact.
  public final func BeginClip(player: ref<PlayerPuppet>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
    if this.invalidated {
      return;
    };
    if this.mode == 11 && !this.holdOn {
      this.StartHold(scriptInterface);
    };
    if this.mode == 12 {
      this.BeginThruster(player, scriptInterface);
      return;
    };
    if this.mode < 8 || this.mode > 10 || !IsDefined(player) {
      return;
    };
    CfWallrunWrapperSet(player, CfWallrunWrapperKey(this.mode == 9), 1.0);
    this.wrapperOn = true;
  }

  // Clears both wrappers if a run set one. Without a player the flag stays up and Tick clears it later.
  public final func ClearWrapper(player: ref<PlayerPuppet>) -> Bool {
    if !this.wrapperOn || !IsDefined(player) {
      return false;
    };
    CfWallrunWrapperClearAll(player);
    this.wrapperOn = false;
    this.wrapperFlush = true;
    return true;
  }

  // Mode 11: start holding the slide float. Called from JumpEvents.OnEnter, so before any wall is seen.
  public final func StartHold(scriptInterface: ref<StateGameScriptInterface>) -> Void {
    if !IsDefined(scriptInterface) {
      return;
    };
    this.holdZeroPending = false;
    this.holdOn = true;
    this.holdRan = false;
    this.holdAir = 0.0;
    this.holdLastFrame = this.frame;
    this.holdSI = scriptInterface;
    if !scriptInterface.SetAnimationParameterFloat(n"slide", 1.0) {
      this.Fail("SetAnimationParameterFloat:slide(hold)");
    };
  }

  // Every eligible air frame while held: write the float again through this frame's interface. Before any run, the hold
  // gives up after 1.0 s of flight (a jump that found no wall); once a run started, run end releases it.
  public final func KeepHold(scriptInterface: ref<StateGameScriptInterface>, dt: Float, running: Bool) -> Void {
    if !this.holdOn {
      this.RetryHoldZero(scriptInterface);
      return;
    };
    if running {
      this.holdRan = true;
    } else {
      this.holdAir += dt;
      // A run existed and is over (whatever ended it): the hold ends with it. The 1.0 s timeout is for a jump with no run.
      if this.holdRan || this.holdAir > 1.0 {
        this.EndHold(scriptInterface);
        return;
      };
    };
    this.holdLastFrame = this.frame;
    this.holdSI = scriptInterface;
    scriptInterface.SetAnimationParameterFloat(n"slide", 1.0);
  }

  // Stop holding: one write of 0 through the given interface, or the last one seen when `scriptInterface` is null.
  public final func EndHold(scriptInterface: ref<StateGameScriptInterface>) -> Void {
    if !this.holdOn {
      return;
    };
    this.holdOn = false;
    this.holdRan = false;
    let si: ref<StateGameScriptInterface> = IsDefined(scriptInterface) ? scriptInterface : this.holdSI;
    this.holdZeroPending = !IsDefined(si) || !si.SetAnimationParameterFloat(n"slide", 0.0);
    if this.holdZeroPending && IsDefined(scriptInterface) && IsDefined(this.holdSI) && this.holdSI != scriptInterface {
      // The given interface refused it: try the retained one once before deferring.
      this.holdZeroPending = !this.holdSI.SetAnimationParameterFloat(n"slide", 0.0);
    };
    if this.holdZeroPending {
      this.Fail("SetAnimationParameterFloat:slide(hold zero)");
    };
    this.holdSI = null;
  }

  // A deferred zero of the slide float, through a current interface. Called from air frames (KeepHold) and the ground update.
  public final func RetryHoldZero(scriptInterface: ref<StateGameScriptInterface>) -> Void {
    if !this.holdZeroPending || this.holdOn || !IsDefined(scriptInterface) {
      return;
    };
    this.holdZeroPending = !scriptInterface.SetAnimationParameterFloat(n"slide", 0.0);
  }

  // The pose setting changed: release everything and keep the rest of a still-running run pose-free (mode 0) until the next
  // BeginRun, so the old mode can't re-arm its wrapper or hold. Both wrapper keys are zeroed whatever CfPose thinks it owns.
  public final func Invalidate(player: ref<PlayerPuppet>) -> Void {
    this.EndThruster(player, "invalidate");
    this.Release(player);
    CfWallrunWrapperClearAll(player);
    this.mode = 0;
    this.invalidated = true;
  }

  // Unconditional zero of both wrapper keys outside a run (session start, player attach, Cyberfall disabled). Leaves the IK
  // and hold bookkeeping to Release.
  public final func ZeroWrappers(player: ref<PlayerPuppet>) -> Void {
    if !IsDefined(player) {
      return;
    };
    // Only an owned thruster state is exited here (no StandEnter for players who never used mode 12); a hand-set one is the
    // harness's to clear (hooks, run-f1.sh cleanup, CfThrusterRelease).
    this.EndThruster(player, "zero");
    CfWallrunWrapperClearAll(player);
    this.wrapperOn = false;
    this.sessionCleared = true;
  }

  public final func NoteWrapper(key: CName, value: Float) -> Void {
    if Equals(key, n"cyberfall_wallrun") {
      this.wrapperQueued = value;
    };
    if Equals(key, n"cyberfall_wallrun_legs") {
      this.wrapperLegsQueued = value;
    };
    if Equals(key, n"cyberfall_thr") {
      this.thrQueued = value;
    };
  }

  // One line for the harness: "wallrun=<q> legs=<q> owned=<b> hold=<b> zero_pending=<b> mode=<n> invalidated=<b> thr=<q>
  // thr_owned=<b>" (the thruster fields last, so prefix matches on the older fields keep working).
  public final func WrapperState() -> String {
    return "wallrun=" + CyberfallF(this.wrapperQueued) + " legs=" + CyberfallF(this.wrapperLegsQueued) + " owned=" + (this.wrapperOn ? "true" : "false")
      + " hold=" + (this.holdOn ? "true" : "false") + " zero_pending=" + (this.holdZeroPending ? "true" : "false")
      + " mode=" + IntToString(this.mode) + " invalidated=" + (this.invalidated ? "true" : "false")
      + " thr=" + CyberfallF(this.thrQueued) + " thr_owned=" + (this.thrOn ? "true" : "false");
  }

  // Take every target off. Safe to call at any time, from any state.
  public final func Release(player: ref<PlayerPuppet>) -> Int32 {
    return this.ReleaseAll(player, true);
  }

  // As Release, but a ClipHold float survives: used by the air states' OnExit, which also fires on a jump -> fall handoff.
  // The next air state refreshes the hold (KeepHold); a ground state's Release, or Tick, ends it.
  public final func ReleaseKeepHold(player: ref<PlayerPuppet>) -> Int32 {
    return this.ReleaseAll(player, false);
  }

  private final func ReleaseAll(player: ref<PlayerPuppet>, endHold: Bool) -> Int32 {
    let had: Int32 = this.Live();
    this.ShowLegs();
    let wrapperCleared: Bool = this.ClearWrapper(player);
    if endHold {
      this.EndHold(null);
      // Schedules its own delayed wrapper flush.
      this.EndThruster(player, "release");
    } else {
      // Air-state handoff (jump -> fall): the thruster state survives like a ClipHold float; the next run frame re-arms the
      // edge, and the watchdog ends it if no run frame follows (a state that skips Tick, e.g. climbing).
      this.NoteThrusterHandoff(player);
    };
    if this.slideOn {
      this.slideOn = false;
      if IsDefined(this.lastSI) {
        this.lastSI.SetAnimationParameterFloat(n"slide", 0.0);
      };
    };
    if this.sigOn && IsDefined(player) {
      this.SendHover(player, 2);
    };
    if !IsDefined(player) {
      this.leftFoot = null;
      this.rightFoot = null;
      this.hand = null;
      ArrayClear(this.pending);
      return had;
    };
    this.Drop(player, this.leftFoot);
    this.leftFoot = null;
    this.Drop(player, this.rightFoot);
    this.rightFoot = null;
    this.Drop(player, this.hand);
    this.hand = null;
    if ArraySize(this.pending) > 0 || wrapperCleared {
      // Tick may not run in the next state (climbing skips it); this makes sure the parked ones go, and clears the wrapper again.
      let flush: ref<CfPoseFlush> = new CfPoseFlush();
      flush.game = player.GetGame();
      GameInstance.GetDelaySystem(player.GetGame()).DelayCallback(flush, 0.1);
    };
    return had;
  }

  // Remove everything parked, whatever its age. Called from the delayed flush.
  public final func Flush(player: ref<PlayerPuppet>) -> Void {
    if !IsDefined(player) {
      ArrayClear(this.pending);
      return;
    };
    if this.wrapperFlush && !this.wrapperOn && !this.thrOn {
      CfWallrunWrapperClearAll(player);
    };
    this.wrapperFlush = false;
    for target in this.pending {
      this.Remove(player, target);
    };
    ArrayClear(this.pending);
  }

  // Every locomotion frame, in every state. Returns how many targets it found outside a run (a leak).
  public final func Tick(player: ref<PlayerPuppet>, running: Bool) -> Int32 {
    let leaked: Int32 = 0;
    let keep: array<ref<CfIkTarget>>;
    this.frame += 1;
    if !this.sessionCleared && !running && IsDefined(player) {
      this.ZeroWrappers(player);
    };
    for target in this.pending {
      if this.frame - target.bornFrame >= 2 {
        this.Remove(player, target);
      } else {
        ArrayPush(keep, target);
      };
    };
    this.pending = keep;
    if this.sigOn && (!running || this.frame - this.lastRunFrame > 2) {
      this.SendHover(player, 2);
      leaked += 1;
    };
    if this.legsHidden && (!running || this.frame - this.lastRunFrame > 2) {
      this.ShowLegs();
      leaked += 1;
    };
    if this.wrapperOn && (!running || this.frame - this.lastRunFrame > 2) {
      if this.ClearWrapper(player) {
        leaked += 1;
      };
    };
    if this.thrOn && (!running || this.frame - this.lastRunFrame > 2) {
      if this.EndThruster(player, "tick") {
        leaked += 1;
      };
    };
    if this.holdOn && this.frame - this.holdLastFrame > 2 {
      // No eligible air frame refreshed the hold (the flight ended somewhere Cyberfall does not see): clear it.
      this.EndHold(null);
    };
    if this.slideOn && !running && this.frame > this.antUntil {
      // An anticipated slide stance that no run followed: clear it (not a leak).
      this.slideOn = false;
      if IsDefined(this.lastSI) {
        this.lastSI.SetAnimationParameterFloat(n"slide", 0.0);
      };
    };
    if this.Live() > 0 && (!running || this.frame - this.lastRunFrame > 2) {
      leaked = this.Release(player);
    };
    return leaked;
  }

  // ---- Mode 12 (Thruster): ownership of the AirThrusters graph state. Helpers and the exit path in ThrusterMode.reds. ----
  // Run start (BeginClip) or a re-arm in RunFrame: wrapper on, then the edge. Without a player nothing is owned.
  public final func BeginThruster(player: ref<PlayerPuppet>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
    if this.invalidated || this.thrOn || !IsDefined(player) {
      return;
    };
    CfThrWrapper(player, true);
    this.thrOn = true;
    this.thrHandoff = false;
    this.thrEnters += 1;
    let via: String = "si";
    if !CfThrEdgeSi(scriptInterface) {
      // No interface, or it refused: the queued path instead.
      this.Fail("SetAnimationParameterFeature:AirThrusterData");
      via = "queued";
      CfThrState(player, 0);
      CfThrState(player, 1);
    };
    CyberfallLog("pose_thr", "\"on\":true,\"via\":\"" + via + "\",\"enters\":" + IntToString(this.thrEnters) + ",\"run_t\":" + CyberfallF(this.runTime));
  }

  // An air-state handoff kept the state (ReleaseKeepHold): re-send the edge through this frame's interface, so a vanilla `Fall`
  // that parked the inner machine in thrusters_end restarts at thrusters_start. Off with Cyberfall.thrRearm false.
  public final func RearmThruster(scriptInterface: ref<StateGameScriptInterface>) -> Void {
    if !this.thrOn || !this.thrHandoff {
      return;
    };
    this.thrHandoff = false;
    if !TweakDBInterface.GetBool(t"Cyberfall.thrRearm", true) {
      return;
    };
    this.thrRearms += 1;
    CyberfallLog("pose_thr", "\"rearm\":" + IntToString(this.thrRearms) + ",\"ok\":" + (CfThrEdgeSi(scriptInterface) ? "true" : "false") + ",\"run_t\":" + CyberfallF(this.runTime));
  }

  // End an owned thruster state (exit + the delayed wrapper flush). Returns whether one was owned. Without a
  // player the flag stays up and the next Tick or Release with a player ends it.
  public final func EndThruster(player: ref<PlayerPuppet>, cause: String) -> Bool {
    if !this.thrOn || !IsDefined(player) {
      return false;
    };
    let airborne: Bool = false;
    let sys: ref<CyberfallSystem> = CyberfallSystem.Get(player.GetGame());
    if IsDefined(sys) {
      airborne = sys.airborne;
    };
    CfThrusterExitFrom(player, airborne, true);
    this.thrOn = false;
    this.thrHandoff = false;
    // The same delayed flush the Clip wrappers get (CfPose.Flush): clears every wrapper key once more in case this clear raced
    // a state change.
    this.wrapperFlush = true;
    let flush: ref<CfPoseFlush> = new CfPoseFlush();
    flush.game = player.GetGame();
    GameInstance.GetDelaySystem(player.GetGame()).DelayCallback(flush, 0.1);
    CyberfallLog("pose_thr", "\"on\":false,\"cause\":\"" + cause + "\",\"airborne\":" + (airborne ? "true" : "false") + ",\"rearms\":" + IntToString(this.thrRearms) + ",\"run_t\":" + CyberfallF(this.runTime));
    return true;
  }

  // An air state's OnExit kept the thruster state (ReleaseKeepHold, jump -> fall). Flag a re-arm for the next run frame and
  // start the watchdog: if no mode-12 run frame follows within 0.25 s (the next state skips Tick, e.g. climbing), end it.
  public final func NoteThrusterHandoff(player: ref<PlayerPuppet>) -> Void {
    if !this.thrOn || !IsDefined(player) {
      return;
    };
    this.thrHandoff = true;
    let w: ref<CfThrWatch> = new CfThrWatch();
    w.game = player.GetGame();
    w.runFrames = this.thrRunFrames;
    GameInstance.GetDelaySystem(player.GetGame()).DelayCallback(w, 0.25);
  }

  // The `pose` object of a run_end line. Call after Release, so `live` is what is still held.
  public final func Summary() -> String {
    let n: Int32 = ArraySize(this.errs);
    let late: Int32 = n * 2 / 3;
    let lateSwaps: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(this.swapTimes) {
      if this.swapTimes[i] >= this.runTime * 0.6667 {
        lateSwaps += 1;
      };
      i += 1;
    };
    let lateSpan: Float = MaxF(this.runTime * 0.3333, 0.05);
    let s: String = "{\"mode\":" + IntToString(this.mode) + ",\"invalidated\":" + (this.invalidated ? "true" : "false") + ",\"adds\":" + IntToString(this.adds) + ",\"removes\":" + IntToString(this.removes)
      + ",\"deferred\":" + IntToString(this.deferred) + ",\"live\":" + IntToString(this.Live()) + ",\"steps\":" + IntToString(this.gait.steps)
      + ",\"dist\":" + CyberfallF(this.dist) + ",\"hand_frames\":" + IntToString(this.handFrames) + ",\"hand_side\":" + IntToString(this.handSide)
      + ",\"feet_frames\":" + IntToString(this.feetFrames) + ",\"api_fail\":" + IntToString(this.apiFails) + ",\"sig_adds\":" + IntToString(this.sigAdds)
      + ",\"ids\":[" + IntToString(this.idMax < 0 ? 0 : this.idMin) + "," + IntToString(Max(this.idMax, 0)) + "]";
    if this.mode == 12 {
      s += ",\"thr_rearms\":" + IntToString(this.thrRearms) + ",\"thr_on\":" + (this.thrOn ? "true" : "false");
    };
    if this.slotsOk {
      let faMin: Float = 1000.0;
      let faMax: Float = -1000.0;
      i = 0;
      while i < ArraySize(this.fa) {
        faMin = MinF(faMin, this.fa[i]);
        faMax = MaxF(faMax, this.fa[i]);
        i += 1;
      };
      s += ",\"slots\":true,\"err_med\":" + CyberfallF(CfMedianFrom(this.errs, 0)) + ",\"err_max\":" + CyberfallF(CfMaxOf(this.errs))
        + ",\"err_late\":" + CyberfallF(CfMedianFrom(this.errs, late)) + ",\"hand_err_med\":" + CyberfallF(CfMedianFrom(this.handErrs, 0))
        + ",\"swaps_s\":" + CyberfallF(Cast<Float>(ArraySize(this.swapTimes)) / MaxF(this.runTime, 0.05))
        + ",\"swaps_s_late\":" + CyberfallF(Cast<Float>(lateSwaps) / lateSpan)
        + ",\"fa_range\":" + CyberfallF(faMax - faMin);
    } else {
      s += ",\"slots\":false";
    };
    return s + "}";
  }
}
