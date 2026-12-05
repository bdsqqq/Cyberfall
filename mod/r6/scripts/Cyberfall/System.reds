// CyberfallSystem: the one owner of Cyberfall's state. The wall controller (CfWall), the slide
// (CfSlide), the player's settings and the airborne flag live here; the locomotion wrappers in
// Wallrun.reds, Slide.reds and WeaponGate.reds call into it. Nothing is mirrored anywhere else.

public class CyberfallSystem extends ScriptableSystem {
  public let wallEnabled: Bool = true;
  public let needsPerk: Bool = true;
  // Set on every air frame, cleared on landing: lets the log tell a landing from any ground-state enter.
  public let airborne: Bool;
  public let sensor: ref<CfSensorStats>;
  private let tweaks: ref<CyberfallTweaksStatus>;
  private let pose: ref<CfPose>;
  public let poseSetting: CyberfallPoseSetting = CyberfallPoseSetting.Glide;
  private let runIndex: Int32;
  private let modeRuns: array<Int32>;
  private let capsLogged: Bool;
  private let wall: ref<CfWall>;
  private let slide: ref<CfSlide>;
  // One flight: from leaving the ground to the next landing.
  private let fT: Float;
  private let fH0: Float;
  private let fPeak: Float;
  private let fDist: Float;
  private let fRuns: Int32;
  private let fKicks: Int32;
  private let fDj: Int32;
  private let fDash: Int32;
  // Dev probe: with Cyberfall.probeAuto true (set by dev/cyberfall-probe.yaml) the first five flights
  // longer than 0.4 s arm the probe themselves, so a handheld without a keyboard can run it.
  private let probeTrials: Int32;

  public static func Get(game: GameInstance) -> ref<CyberfallSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(NameOf<CyberfallSystem>()) as CyberfallSystem;
  }

  private final func Ensure() -> Void {
    if !IsDefined(this.wall) {
      this.tweaks = new CyberfallTweaksStatus();
      this.pose = new CfPose();
      this.pose.Init();
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      ArrayPush(this.modeRuns, 0);
      this.sensor = new CfSensorStats();
      this.wall = new CfWall();
      this.wall.Init(CyberfallDefaultK());
      this.slide = new CfSlide();
      this.slide.Init(CyberfallDefaultK());
    };
  }

  public final func Wall() -> ref<CfWall> {
    this.Ensure();
    return this.wall;
  }

  public final func Slide() -> ref<CfSlide> {
    this.Ensure();
    return this.slide;
  }

  // Test rig: the last lines logged, oldest first. DrainLines hands them over and empties the buffer.
  private let lines: array<String>;

  public final func PushLine(line: String) -> Void {
    ArrayPush(this.lines, line);
    if ArraySize(this.lines) > 600 {
      ArrayErase(this.lines, 0);
    };
  }

  public final func DrainLines() -> array<String> {
    let out: array<String> = this.lines;
    ArrayClear(this.lines);
    return out;
  }

  // Player attach (new game, load, reattach): zero both wrapper keys outside any run, whatever set them before. CfPose.Tick
  // does it again on the first locomotion frame of the session, in case the player was not ready here.
  private final func OnPlayerAttach(request: ref<PlayerAttachRequest>) -> Void {
    this.Ensure();
    let player: ref<PlayerPuppet> = request.owner as PlayerPuppet;
    if !IsDefined(player) || this.wall.Running() {
      return;
    };
    this.pose.Release(player);
    this.pose.ZeroWrappers(player);
  }

  public final func Pose() -> ref<CfPose> {
    this.Ensure();
    return this.pose;
  }

  // The pose mode for the next run. Cycle (the test build's default) walks blocks of 6 runs: A, B, C, D, A...
  public final func NextPoseMode() -> Int32 {
    let mode: Int32 = 0;
    if Equals(this.poseSetting, CyberfallPoseSetting.Cycle) {
      let block: Int32 = this.runIndex / 6;
      mode = block - (block / 8) * 8;
    } else {
      if Equals(this.poseSetting, CyberfallPoseSetting.Fall) {
        mode = 1;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.Step) {
        mode = 2;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.Glide) {
        mode = 3;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.Orient) {
        mode = 4;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.Sink) {
        mode = 5;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.Hide) {
        mode = 6;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.SlidePose) {
        mode = 7;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.Clip) {
        mode = 8;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.ClipLegs) {
        mode = 9;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.ClipIK) {
        mode = 10;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.ClipHold) {
        mode = 11;
      };
      if Equals(this.poseSetting, CyberfallPoseSetting.Thruster) {
        mode = 12;
      };
    };
    this.runIndex += 1;
    return mode;
  }

  // pose_sample lines only for the first 3 runs of each mode, so the log stays small.
  public final func PoseSampling(mode: Int32) -> Bool {
    if mode < 0 || mode >= ArraySize(this.modeRuns) {
      return false;
    };
    this.modeRuns[mode] = this.modeRuns[mode] + 1;
    return this.modeRuns[mode] <= 3;
  }

  // Test knob: the gravity of the sink mode, negative m/s2. Read from Cyberfall.sinkGravity, default -3.
  public final func SinkGravity() -> Float {
    return TweakDBInterface.GetFloat(t"Cyberfall.sinkGravity", -3.0);
  }

  // ClipHold starts holding the slide float at jump entry, before a wall exists.
  public final func HoldFromJump() -> Bool {
    return Equals(this.poseSetting, CyberfallPoseSetting.ClipHold);
  }

  public final func PoseLabelOn() -> Bool {
    return Equals(this.poseSetting, CyberfallPoseSetting.Cycle);
  }

  // Once per session: which body slots the player has, so the foot measurements can be trusted.
  public final func LogPoseCaps(player: ref<PlayerPuppet>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
    if this.capsLogged {
      return;
    };
    this.capsLogged = true;
    let pos: Vector4;
    CyberfallLog("pose_caps", "\"slots\":{\"LeftFoot\":" + (CyberfallSlotPos(player, n"LeftFoot", pos) ? "true" : "false")
      + ",\"RightFoot\":" + (CyberfallSlotPos(player, n"RightFoot", pos) ? "true" : "false")
      + ",\"LeftHand\":" + (CyberfallSlotPos(player, n"LeftHand", pos) ? "true" : "false")
      + ",\"RightHand\":" + (CyberfallSlotPos(player, n"RightHand", pos) ? "true" : "false")
      + ",\"Hips\":" + (CyberfallSlotPos(player, n"Hips", pos) ? "true" : "false")
      + ",\"Head\":" + (CyberfallSlotPos(player, n"Head", pos) ? "true" : "false") + "},\"cam_ok\":" + (CyberfallCameraIsFlat(scriptInterface) ? "true" : "false"));
  }

  // The player's settings. Percentages are fractions here: 1.0 is Titanfall.
  public final func SetSettings(wallEnabled: Bool, needsPerk: Bool, speed: Float, tilt: Float, slideEnabled: Bool, pose: CyberfallPoseSetting) -> Void {
    this.Ensure();
    let poseChanged: Bool = NotEquals(this.poseSetting, pose);
    this.poseSetting = pose;
    this.wallEnabled = wallEnabled;
    this.needsPerk = needsPerk;
    // Read again on every change: the tweak flats may not have been loaded the first time.
    let k: ref<CyberfallK> = CyberfallScaleK(CyberfallBaseK(this.tweaks), speed, tilt);
    this.wall.k = k;
    this.slide.k = k;
    this.slide.enabled = slideEnabled;
    if !slideEnabled {
      this.slide.End();
    };
    if !wallEnabled {
      this.wall.Reset();
    };
    // Wall off, or a new pose mode: release the pose, so a wrapper or held float of the old mode never outlives it. A run
    // still going (mode-only change) continues pose-free until the next run start (CfPose.Invalidate), so the old mode
    // can't re-arm. Both wrapper keys are zeroed unconditionally either way, whether or not this run set one.
    let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
    if !wallEnabled || poseChanged {
      if this.wall.Running() {
        this.pose.Invalidate(player);
      } else {
        this.pose.Release(player);
      };
      this.pose.ZeroWrappers(player);
    };
    CyberfallLog("settings", "\"wall\":" + (wallEnabled ? "true" : "false") + ",\"needs_perk\":" + (needsPerk ? "true" : "false")
      + ",\"speed\":" + CyberfallF(speed) + ",\"tilt\":" + CyberfallF(tilt) + ",\"slide\":" + (slideEnabled ? "true" : "false")
      + ",\"wall_speed_ms\":" + CyberfallF(k.speed) + ",\"kick_out_ms\":" + CyberfallF(k.kickOut) + ",\"kick_up_ms\":" + CyberfallF(k.kickUp)
      + ",\"pose\":" + IntToString(EnumInt(pose)) + ",\"tweaks\":\"" + this.tweaks.Line() + "\",\"tweaks_vs_builtin\":" + CyberfallF(CyberfallKDiff(k, CyberfallScaleK(CyberfallDefaultK(), speed, tilt))));
  }

  public final func TweaksLine() -> String {
    this.Ensure();
    return this.tweaks.Line();
  }

  public final func MayWallrun(scriptInterface: ref<StateGameScriptInterface>) -> Bool {
    if !this.wallEnabled {
      return false;
    };
    return !this.needsPerk || CyberfallHasAirDash(scriptInterface);
  }

  // Every air frame, with the game's velocity.
  public final func NoteAirFrame(v: Vector4, dt: Float) -> Void {
    let h: Float = CfFlatLen(v);
    if !this.airborne {
      this.airborne = true;
      this.fT = 0.0;
      this.fH0 = h;
      this.fPeak = h;
      this.fDist = 0.0;
      this.fRuns = 0;
      this.fKicks = 0;
      this.fDj = 0;
      this.fDash = 0;
    };
    this.fT += dt;
    if this.fT >= 0.4 && this.fT - dt < 0.4 && this.probeTrials < 5 && TweakDBInterface.GetBool(t"Cyberfall.probeAuto", false) {
      this.probeTrials += 1;
      GameInstance.GetQuestsSystem(this.GetGameInstance()).SetFactStr("cyberfall_probe", 1);
      CyberfallLog("probe_arm", "\"n\":" + IntToString(this.probeTrials));
    };
    this.fDist += h * dt;
    this.fPeak = MaxF(this.fPeak, h);
  }

  // kind: 0 run started, 1 kick, 2 double jump, 3 air dash.
  public final func NoteFlightEvent(kind: Int32) -> Void {
    if kind == 0 {
      this.fRuns += 1;
    };
    if kind == 1 {
      this.fKicks += 1;
    };
    if kind == 2 {
      this.fDj += 1;
    };
    if kind == 3 {
      this.fDash += 1;
    };
  }

  // A real landing: V was in the air and is on the ground now. Plain hops are logged as the baseline.
  public final func Landed(v: Vector4, landing: Int32, host: String) -> Void {
    if !this.airborne {
      return;
    };
    this.airborne = false;
    CyberfallLog("land", "\"v\":" + CyberfallVec(v) + ",\"landing\":" + IntToString(landing) + "," + host);
    if this.fT >= 0.3 || this.fRuns + this.fKicks + this.fDj + this.fDash > 0 {
      CyberfallLog("flight_end", "\"air_time\":" + CyberfallF(this.fT) + ",\"h_takeoff\":" + CyberfallF(this.fH0) + ",\"h_peak\":" + CyberfallF(this.fPeak)
        + ",\"h_landing\":" + CyberfallF(CfFlatLen(v)) + ",\"dist_h\":" + CyberfallF(this.fDist) + ",\"runs\":" + IntToString(this.fRuns)
        + ",\"kicks\":" + IntToString(this.fKicks) + ",\"double_jumps\":" + IntToString(this.fDj) + ",\"air_dashes\":" + IntToString(this.fDash)
        + ",\"ik\":[" + IntToString(this.pose.sAdds) + "," + IntToString(this.pose.sRemoves) + "," + IntToString(ArraySize(this.pose.pending)) + "," + IntToString(this.pose.Live()) + "]");
    };
  }
}

public func CyberfallWallOf(game: GameInstance) -> ref<CfWall> {
  return CyberfallSystem.Get(game).Wall();
}

public func CyberfallSlideOf(game: GameInstance) -> ref<CfSlide> {
  return CyberfallSystem.Get(game).Slide();
}
