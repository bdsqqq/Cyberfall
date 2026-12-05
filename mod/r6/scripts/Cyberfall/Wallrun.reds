// Cyberfall: Titanfall 2 wallrunning, in redscript. Each air frame: read the wall, give the
// controller (CfWall in Pilot.reds, owned by CyberfallSystem) the game's velocity and the stick,
// and apply the velocity it wants as a one-frame impulse.

// Air states a wallrun can happen in.
public func CyberfallIsWallrunAirState(state: CName) -> Bool {
  return Equals(state, n"jump") || Equals(state, n"doubleJump") || Equals(state, n"dodgeAir")
      || Equals(state, n"fall") || Equals(state, n"unsecureFootingFall") || Equals(state, n"slideFall")
      || Equals(state, n"chargeJump");
}

// Air Dash, Reflexes tree.
public func CyberfallHasAirDash(scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let owner: ref<GameObject> = scriptInterface.executionOwner;
  return PlayerDevelopmentSystem.GetInstance(owner).IsNewPerkBought(owner, gamedataNewPerkType.Reflexes_Central_Milestone_3) == 3;
}

public func CyberfallSetReading(reading: ref<CfReading>, has: Bool, nx: Float, ny: Float, nz: Float, distance: Float, heights: Int32) -> Void {
  reading.has = has;
  reading.normal = CfV(nx, ny, nz);
  reading.distance = distance;
  reading.heights = heights;
}

// A temporary `impulse` that isn't set again is applied on two frames (docs/game-hooks.md, measured:
// a kick landed at about twice its push). So every write is remembered, and the next locomotion
// frame zeroes it unless that frame writes a new one. See CyberfallFlushImpulse.
public func CyberfallApplyImpulse(stateContext: ref<StateContext>, impulse: Vector4) -> Void {
  stateContext.SetTemporaryVectorParameter(n"impulse", impulse, true);
  stateContext.SetPermanentBoolParameter(n"cyberfallImpulseLive", Vector4.Length(impulse) > 0.0, true);
}

public func CyberfallFlushImpulse(stateContext: ref<StateContext>) -> Void {
  if stateContext.GetBoolParameter(n"cyberfallImpulseLive", true) {
    stateContext.SetTemporaryVectorParameter(n"impulse", new Vector4(0.0, 0.0, 0.0, 0.0), true);
    stateContext.SetPermanentBoolParameter(n"cyberfallImpulseLive", false, true);
  };
}

@addField(LocomotionAirEvents)
private let m_cyberfallGravityOff: Bool;

@wrapMethod(LocomotionAirEvents)
protected func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  CyberfallSystem.Get(scriptInterface.GetGame()).NoteAirFrame(DefaultTransition.GetLinearVelocity(scriptInterface), timeDelta);
  CyberfallSlideNoteAirFrame(timeDelta, stateContext, scriptInterface);
  CyberfallSlideSoftenLanding(stateContext, scriptInterface.GetGame());
  this.CyberfallWallUpdate(timeDelta, stateContext, scriptInterface);
}

@wrapMethod(LocomotionAirEvents)
public func OnExit(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  this.CyberfallRestoreGravity(stateContext, scriptInterface);
  // Keeps a ClipHold float across jump -> fall / doubleJump handoffs; the next air frame refreshes it or Tick ends it.
  CyberfallSystem.Get(scriptInterface.GetGame()).Pose().ReleaseKeepHold(scriptInterface.executionOwner as PlayerPuppet);
  wrappedMethod(stateContext, scriptInterface);
}

// Mode ClipHold: the slide float goes on at jump entry, after vanilla's own Jump event, so the slide start clip runs before
// the wall is reached. Released with the run (Pose.Release) or when no run follows within 1.0 s (Pose.KeepHold).
@wrapMethod(JumpEvents)
protected func OnEnter(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(stateContext, scriptInterface);
  let sys: ref<CyberfallSystem> = CyberfallSystem.Get(scriptInterface.GetGame());
  if sys.HoldFromJump() && sys.MayWallrun(scriptInterface) {
    sys.Pose().StartHold(scriptInterface);
  };
}

// A forced state change (cutscene, vehicle, death) skips OnExit: without this a wallrun left the
// controller running, the camera rolled and, now, the body's IK targets attached.
@wrapMethod(LocomotionAirEvents)
public func OnForcedExit(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(stateContext, scriptInterface);
  let sys: ref<CyberfallSystem> = CyberfallSystem.Get(scriptInterface.GetGame());
  sys.Pose().Release(scriptInterface.executionOwner as PlayerPuppet);
  if sys.Wall().Running() {
    sys.Wall().Reset();
    this.CyberfallRestoreGravity(stateContext, scriptInterface);
    CyberfallLevelCamera(scriptInterface);
  };
}

// The game's charge jump stays off on walls and just after leaving one.
@wrapMethod(ChargeJumpDecisions)
protected const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let wall: ref<CfWall> = CyberfallWallOf(scriptInterface.GetGame());
  if wall.Running() || wall.Ended() == 1 || wall.kickWindow > 0.0 {
    return false;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// Jump on a wall, or just after leaving one, is a kick, not a double jump.
@wrapMethod(DoubleJumpDecisions)
protected const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let wall: ref<CfWall> = CyberfallWallOf(scriptInterface.GetGame());
  if wall.Running() || wall.Ended() == 1 || wall.kickWindow > 0.0 {
    return false;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// Event log: a double jump, whether or not a wall was involved.
@wrapMethod(DoubleJumpEvents)
public func OnEnter(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(stateContext, scriptInterface);
  CyberfallSystem.Get(scriptInterface.GetGame()).NoteFlightEvent(2);
  CyberfallLog("air_move", "\"kind\":\"double_jump\",\"v\":" + CyberfallVec(DefaultTransition.GetLinearVelocity(scriptInterface)) + "," + CyberfallHost(stateContext, scriptInterface, 0.0));
}

// The air dash itself.
@wrapMethod(DodgeAirEvents)
protected func OnEnter(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(stateContext, scriptInterface);
  CyberfallSystem.Get(scriptInterface.GetGame()).NoteFlightEvent(3);
  CyberfallLog("air_move", "\"kind\":\"air_dash\",\"v\":" + CyberfallVec(DefaultTransition.GetLinearVelocity(scriptInterface)) + "," + CyberfallHost(stateContext, scriptInterface, 0.0));
}

// The air dash ("dodge") is a ground state class, so this also fires mid-air.
@wrapMethod(LocomotionGroundEvents)
public func OnEnter(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(stateContext, scriptInterface);
  let sys: ref<CyberfallSystem> = CyberfallSystem.Get(scriptInterface.GetGame());
  if this.IsTouchingGround(scriptInterface) {
    sys.Landed(DefaultTransition.GetLinearVelocity(scriptInterface), stateContext.GetIntParameter(n"LandingType", true), CyberfallHost(stateContext, scriptInterface, 0.0));
    sys.Wall().TouchedGround();
  } else {
    sys.Wall().AirDash();
  };
  sys.Pose().Release(scriptInterface.executionOwner as PlayerPuppet);
  CyberfallLevelCamera(scriptInterface);
}

// unsecureFootingFall (slipping off an edge) can't double jump or dash until landing,
// and the game also picks it mid-wallrun. Fall normally instead.
@wrapMethod(UnsecureFootingFallDecisions)
protected const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if CyberfallSystem.Get(scriptInterface.GetGame()).wallEnabled {
    return false;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// doubleJump can't re-enter itself, so once a wall gives the double jump back, drop to fall.
@wrapMethod(FallDecisions)
protected const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if CyberfallSystem.Get(scriptInterface.GetGame()).wallEnabled && !CyberfallWallOf(scriptInterface.GetGame()).Running()
      && Equals(stateContext.GetStateMachineCurrentState(n"Locomotion"), n"doubleJump")
      && stateContext.GetIntParameter(n"currentNumberOfJumps", true) == 0 {
    return true;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

public func CyberfallRollQuat(roll: Float) -> Quaternion {
  let angles: EulerAngles;
  angles.Roll = roll;
  return EulerAngles.ToQuat(angles);
}

public func CyberfallLevelCamera(scriptInterface: ref<StateGameScriptInterface>) -> Void {
  let player: ref<PlayerPuppet> = scriptInterface.executionOwner as PlayerPuppet;
  if IsDefined(player) {
    CyberfallWallOf(scriptInterface.GetGame()).CameraRoll(1000.0);
    player.GetFPPCameraComponent().SetLocalOrientation(CyberfallRollQuat(0.0));
  };
}

@addMethod(LocomotionAirEvents)
private final func CyberfallWallUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  let sys: ref<CyberfallSystem> = CyberfallSystem.Get(scriptInterface.GetGame());
  let wall: ref<CfWall> = sys.Wall();
  let state: CName = stateContext.GetStateMachineCurrentState(n"Locomotion");
  let wasRunning: Bool = wall.Running();

  if !CyberfallIsWallrunAirState(state) || this.IsTouchingGround(scriptInterface) || !sys.MayWallrun(scriptInterface) {
    if wasRunning {
      wall.Reset();
      this.CyberfallRestoreGravity(stateContext, scriptInterface);
      CyberfallLevelCamera(scriptInterface);
      // This frame ended an active run: full release, the ClipHold float included (through this frame's interface).
      sys.Pose().EndHold(scriptInterface);
      sys.Pose().Release(scriptInterface.executionOwner as PlayerPuppet);
      return;
    };
    // No run yet: a ClipHold float may outlive this frame (the first jump frames can still touch the ground); it is refreshed
    // while the state stays a wallrun air state and Cyberfall may run, and ended by a ground state, Tick, or its 1.0 s timeout.
    sys.Pose().ReleaseKeepHold(scriptInterface.executionOwner as PlayerPuppet);
    if CyberfallIsWallrunAirState(state) && sys.MayWallrun(scriptInterface) {
      sys.Pose().KeepHold(scriptInterface, timeDelta, false);
    } else {
      sys.Pose().EndHold(scriptInterface);
    };
    return;
  };
  if wasRunning && Equals(state, n"dodgeAir") {
    wall.Reset();
    this.CyberfallRestoreGravity(stateContext, scriptInterface);
    sys.Pose().Release(scriptInterface.executionOwner as PlayerPuppet);
    return;
  };

  let velocity: Vector4 = DefaultTransition.GetLinearVelocity(scriptInterface);
  let position: Vector4 = DefaultTransition.GetPlayerPosition(scriptInterface);
  CyberfallLogSession(stateContext, sys.TweaksLine());
  CyberfallLogSeen(stateContext, velocity);
  this.CyberfallReadWall(scriptInterface, position, velocity, wall.reading);

  // The stick is read in the camera's frame (Titanfall: input is relative to the view); the body may lag the camera in the air.
  let bodyForward: Vector4 = scriptInterface.executionOwner.GetWorldForward();
  let facing: Vector4 = CyberfallCameraFlat(scriptInterface, bodyForward);
  wall.velocity = velocity;
  wall.input.forward = scriptInterface.GetActionValue(n"MoveY");
  wall.input.right = scriptInterface.GetActionValue(n"MoveX");
  wall.input.facingX = facing.X;
  wall.input.facingY = facing.Y;
  wall.input.jump = scriptInterface.IsActionJustPressed(n"Jump");
  wall.input.crouch = scriptInterface.IsActionJustPressed(n"Crouch") || scriptInterface.IsActionJustTapped(n"ToggleCrouch");

  let running: Bool = wall.Step(this.CyberfallGroundClear(scriptInterface, position), timeDelta);
  CyberfallSensorCompare(sys, scriptInterface, position, velocity, wall.reading, wall);
  CyberfallInterruptReloadOnWall(stateContext, scriptInterface);
  if wall.RefreshAirMoves() {
    stateContext.SetPermanentIntParameter(n"currentNumberOfJumps", 0, true);
    stateContext.SetPermanentIntParameter(n"currentNumberOfAirDodges", 0, true);
    stateContext.SetPermanentBoolParameter(n"disableAirDash", false, true);
  };
  sys.Pose().KeepHold(scriptInterface, timeDelta, running);
  if !running && !wasRunning && Equals(sys.poseSetting, CyberfallPoseSetting.SlidePose) {
    sys.Pose().Anticipate(scriptInterface, wall.reading.has, wall.reading.distance);
  };
  if !running && !wasRunning && wall.Ended() != 1 {
    wall.AdvanceAir(timeDelta);
    this.CyberfallApplyCameraRoll(scriptInterface, timeDelta);
    return;
  };

  let wanted: Vector4 = wall.velocity;
  let player: ref<PlayerPuppet> = scriptInterface.executionOwner as PlayerPuppet;
  let pose: ref<CfPose> = sys.Pose();
  let normal: Vector4 = wall.state.running ? wall.state.normal : wall.state.lastNormal;
  let runDir: Vector4 = CfNormOr(CfFlat(wanted), CfRunTangent(velocity, normal));
  let camVsBody: Float = CfAngleDeg(bodyForward, facing);
  if wall.Started() {
    sys.NoteFlightEvent(0);
    sys.LogPoseCaps(player, scriptInterface);
    let mode: Int32 = sys.NextPoseMode();
    pose.BeginRun(mode, sys.PoseSampling(mode));
    pose.BeginClip(player, scriptInterface);
    if sys.PoseLabelOn() {
      CyberfallScreenLabel(scriptInterface.GetGame(), "CYBERFALL POSE " + CfPoseModeName(mode));
    };
    let wish: Vector4 = wall.input.Wish();
    CyberfallLog("run_start", "\"v_in\":" + CyberfallVec(velocity) + ",\"v_cmd\":" + CyberfallVec(wanted) + "," + CyberfallHost(stateContext, scriptInterface, timeDelta)
      + ",\"cam_yaw\":" + CyberfallF(CyberfallYaw(facing)) + ",\"body_yaw\":" + CyberfallF(CyberfallYaw(bodyForward)) + ",\"run_yaw\":" + CyberfallF(CyberfallYaw(runDir))
      + ",\"cam_vs_run\":" + CyberfallF(CfAngleDeg(facing, runDir)) + ",\"cam_vs_body\":" + CyberfallF(camVsBody)
      + ",\"stick_vs_run\":" + CyberfallF(CfDot(wish, wish) > 0.0 ? CfAngleDeg(runDir, wish) : 999.0)
      + ",\"n\":[" + CyberfallF(normal.X) + "," + CyberfallF(normal.Y) + "],\"side\":" + CyberfallF(CfWallSide(normal, bodyForward)) + ",\"ahead\":" + CyberfallF(CfWallAhead(normal, bodyForward))
      + ",\"sector\":" + IntToString(CfWishAlong(wish, velocity, normal)) + ",\"facing_src\":\"" + (CyberfallCameraIsFlat(scriptInterface) ? "cam" : "body") + "\",\"pose_mode\":" + IntToString(mode)
      + ",\"hands_free\":" + (CyberfallHandsFree(scriptInterface) ? "true" : "false")
      + ",\"shoot_blocked\":" + (CyberfallWallBlocksShooting(scriptInterface.executionOwner) ? "true" : "false") + ",\"reload_blocked\":" + (CyberfallWallBlocksReload(scriptInterface.executionOwner) ? "true" : "false"));
    CyberfallLogCommand(stateContext, 1, wanted);
  };
  if running {
    let tangent: Vector4 = CfRunTangent(wanted, normal);
    let side: Vector4 = CfV(-normal.Y, normal.X, 0.0);
    pose.Track(timeDelta, CfWishAlong(wall.input.Wish(), velocity, normal), camVsBody, CfDot(wanted, side));
    let gap: Float = pose.Gap(wall.reading.has, wall.reading.distance);
    pose.RunFrame(player, scriptInterface, position, normal, tangent, bodyForward, gap, CfDot(wanted, tangent), timeDelta, CyberfallHandsFree(scriptInterface));
  };
  if wall.Ended() != 0 {
    pose.Release(player);
    if wall.Ended() == 1 {
      pose.Kick(scriptInterface);
    };
    CyberfallLog("run_end", "\"cause\":" + IntToString(wall.Ended()) + ",\"v_in\":" + CyberfallVec(velocity) + ",\"v_cmd\":" + CyberfallVec(wanted) + "," + CyberfallHost(stateContext, scriptInterface, timeDelta)
      + ",\"dur\":" + CyberfallF(pose.runTime) + ",\"cam_vs_body_max\":" + CyberfallF(pose.camBodyMax)
      + ",\"sec\":[" + IntToString(pose.sec[0]) + "," + IntToString(pose.sec[1]) + "," + IntToString(pose.sec[2]) + "," + IntToString(pose.sec[3]) + "],\"turns\":" + IntToString(pose.turns)
      + ",\"turn_s\":" + CyberfallF(pose.turnSeconds) + ",\"pose\":" + pose.Summary());
    if wall.Ended() == 1 {
      sys.NoteFlightEvent(1);
      CyberfallLogCommand(stateContext, 2, wanted);
    };
  };
  CyberfallApplyImpulse(stateContext, wanted - velocity);
  if running {
    // Mode F (5): a gentle sink instead of none. The graph holds its calm fall pose only while V sinks faster than 1 m/s.
    this.CyberfallGravityOff(stateContext, pose.mode == 5 ? sys.SinkGravity() : 0.0);
  } else {
    this.CyberfallRestoreGravity(stateContext, scriptInterface);
  };
  this.CyberfallApplyCameraRoll(scriptInterface, timeDelta);
}

// Nearest wall at knee, chest and head height, to the sides and diagonally ahead,
// and how many of those heights see it. Distance is measured straight out from the wall.
@addMethod(LocomotionAirEvents)
private final func CyberfallReadWall(scriptInterface: ref<StateGameScriptInterface>, position: Vector4, velocity: Vector4, reading: ref<CfReading>) -> Void {
  let radius: Float = 0.40;
  let k: ref<CyberfallK> = CyberfallWallOf(scriptInterface.GetGame()).k;
  let reach: Float = radius + k.stickDistance;
  let queries: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(scriptInterface.owner.GetGame());
  let heights: array<Float>;
  let centre: Vector4;
  let heading: Vector4 = Vector4.Normalize2D(velocity);
  let side: Vector4 = new Vector4(-heading.Y, heading.X, 0.0, 0.0);
  let best: TraceResult;
  let bestDistance: Float = 1000.0;
  let hit: TraceResult;
  let directions: array<Vector4>;
  let length: Float;
  let distance: Float;
  let maxNormalZ: Float = k.wallMaxNormalZ;
  let facings: array<Vector4>;
  let nearest: Float;
  let nearestFacing: Vector4;
  let seen: Int32 = 0;
  if Vector4.Length2D(velocity) < 0.01 {
    CyberfallSetReading(reading, false, 0.0, 0.0, 0.0, 0.0, 0);
    return;
  };
  ArrayPush(directions, side);
  ArrayPush(directions, side * -1.0);
  ArrayPush(directions, Vector4.Normalize2D(heading + side));
  ArrayPush(directions, Vector4.Normalize2D(heading - side));
  ArrayPush(heights, 0.4);
  ArrayPush(heights, 0.9);
  ArrayPush(heights, 1.4);
  for height in heights {
    centre = position + new Vector4(0.0, 0.0, height, 0.0);
    nearest = 1000.0;
    nearestFacing = new Vector4(0.0, 0.0, 0.0, 0.0);
    for direction in directions {
      length = AbsF(Vector4.Dot2D(direction, heading)) > 0.1 ? reach * 1.42 : reach;
      if queries.SyncRaycastByCollisionGroup(centre, centre + direction * length, n"Static", hit, true, false) && AbsF(hit.normal.Z) < maxNormalZ {
        distance = AbsF(Vector4.Dot2D(centre - Vector4.Vector3To4(hit.position), Vector4.Normalize2D(Vector4.Vector3To4(hit.normal)))) - radius;
        if distance < nearest {
          nearest = distance;
          nearestFacing = Vector4.Normalize2D(Vector4.Vector3To4(hit.normal));
        };
        if distance < bestDistance {
          bestDistance = distance;
          best = hit;
        };
      };
    };
    ArrayPush(facings, nearestFacing);
  };
  if bestDistance >= 1000.0 {
    CyberfallSetReading(reading, false, 0.0, 0.0, 0.0, 0.0, 0);
    return;
  };
  for facing in facings {
    if Vector4.Dot2D(facing, Vector4.Normalize2D(Vector4.Vector3To4(best.normal))) > 0.9 {
      seen += 1;
    };
  };
  CyberfallSetReading(reading, true, best.normal.X, best.normal.Y, best.normal.Z, MaxF(bestDistance, 0.0), seen);
}

@addMethod(LocomotionAirEvents)
private final func CyberfallGroundClear(scriptInterface: ref<StateGameScriptInterface>, position: Vector4) -> Bool {
  let hit: TraceResult;
  let from: Vector4 = position + new Vector4(0.0, 0.0, 0.1, 0.0);
  let to: Vector4 = position - new Vector4(0.0, 0.0, CyberfallWallOf(scriptInterface.GetGame()).k.groundClearance, 0.0);
  return !GameInstance.GetSpatialQueriesSystem(scriptInterface.owner.GetGame()).SyncRaycastByCollisionGroup(from, to, n"Static", hit, true, false);
}

@addMethod(LocomotionAirEvents)
private final func CyberfallGravityOff(stateContext: ref<StateContext>, gravity: Float) -> Void {
  let params: ref<LocomotionParameters> = new LocomotionParameters();
  this.GetStateDefaultLocomotionParameters(params);
  params.SetUpwardsGravity(gravity);
  params.SetDownwardsGravity(gravity);
  stateContext.SetTemporaryScriptableParameter(n"locomotionParameters", params, true);
  this.m_cyberfallGravityOff = true;
}

@addMethod(LocomotionAirEvents)
private final func CyberfallRestoreGravity(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  if this.m_cyberfallGravityOff {
    this.SetLocomotionParameters(stateContext, scriptInterface);
    this.m_cyberfallGravityOff = false;
  };
}

@addMethod(LocomotionAirEvents)
private final func CyberfallApplyCameraRoll(scriptInterface: ref<StateGameScriptInterface>, timeDelta: Float) -> Void {
  let player: ref<PlayerPuppet> = scriptInterface.executionOwner as PlayerPuppet;
  if !IsDefined(player) {
    return;
  };
  let roll: Float = Rad2Deg(CyberfallWallOf(scriptInterface.GetGame()).CameraRoll(timeDelta));
  player.GetFPPCameraComponent().SetLocalOrientation(CyberfallRollQuat(roll));
}
