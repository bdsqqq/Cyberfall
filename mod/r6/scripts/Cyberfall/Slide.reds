// Cyberfall: Titanfall 2 momentum slide, in redscript. Crouch into a landing to slide at the speed V fell with.
// Each slide frame: step CfSlide (PilotSlide.reds, owned by CyberfallSystem) and apply the difference as an impulse.

public func CyberfallCrouchHeld(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  return scriptInterface.GetActionValue(n"Crouch") > 0.0 || stateContext.GetConditionBool(n"CrouchToggled");
}

// The game only checks the slide's enter condition after a crouch input on the ground,
// so an armed landing slide switches it on itself.
@addField(PlayerPuppet)
public let m_cyberfallSlideDecisions: array<wref<SlideDecisions>>;

@wrapMethod(CrouchDecisions)
protected func OnAttach(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(stateContext, scriptInterface);
  let slide: ref<SlideDecisions> = this as SlideDecisions;
  let player: ref<PlayerPuppet> = scriptInterface.executionOwner as PlayerPuppet;
  if IsDefined(slide) && IsDefined(player) {
    let live: array<wref<SlideDecisions>>;
    for decisions in player.m_cyberfallSlideDecisions {
      if IsDefined(decisions) {
        ArrayPush(live, decisions);
      };
    };
    ArrayPush(live, slide);
    player.m_cyberfallSlideDecisions = live;
  };
}

// Every air frame: fall speed and crouch input. With toggle crouch, a tap or hold toggles.
public func CyberfallSlideNoteAirFrame(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  let slide: ref<CfSlide> = CyberfallSlideOf(scriptInterface.GetGame());
  let velocity: Vector4 = DefaultTransition.GetLinearVelocity(scriptInterface);
  let pressed: Bool = scriptInterface.IsActionJustPressed(n"Crouch");
  let held: Bool = CyberfallCrouchHeld(stateContext, scriptInterface);
  let tap: Bool = scriptInterface.IsActionJustTapped(n"ToggleCrouch") || scriptInterface.IsActionJustHeld(n"ToggleCrouch");
  slide.NoteAir(velocity.X, velocity.Y, pressed, held, tap, timeDelta);
  let player: ref<PlayerPuppet> = scriptInterface.executionOwner as PlayerPuppet;
  if slide.WantsLanding() && IsDefined(player) {
    for decisions in player.m_cyberfallSlideDecisions {
      if IsDefined(decisions) {
        decisions.EnableOnEnterCondition(true);
      };
    };
  };
}

public func CyberfallSlideOnLanding(game: GameInstance, grounded: Bool) -> Bool {
  let slide: ref<CfSlide> = CyberfallSlideOf(game);
  return grounded && slide.enabled && slide.WantsLanding();
}

// Landing from a sprint goes straight into the slide.
@wrapMethod(SlideDecisions)
protected const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if CyberfallSlideOnLanding(scriptInterface.GetGame(), this.IsTouchingGround(scriptInterface)) {
    return true;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// So does landing to a stand.
@wrapMethod(StandDecisions)
protected final const func ToSlide(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if CyberfallSlideOnLanding(scriptInterface.GetGame(), this.IsTouchingGround(scriptInterface)) {
    return true;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// The plugin ended the slide: leave now, not after the minimum slide time.
@wrapMethod(SlideDecisions)
protected const func ShouldExit(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let slide: ref<CfSlide> = CyberfallSlideOf(scriptInterface.GetGame());
  if slide.enabled && !slide.active {
    return true;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// Sprint speed for the slide, and a landing that didn't slide forgets the fall.
@wrapMethod(LocomotionEventsTransition)
public func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  // Runs first in every locomotion frame, so a frame that writes an impulse still wins.
  CyberfallFlushImpulse(stateContext);
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  let poseSys: ref<CyberfallSystem> = CyberfallSystem.Get(scriptInterface.GetGame());
  let leaked: Int32 = poseSys.Pose().Tick(scriptInterface.executionOwner as PlayerPuppet, poseSys.Wall().Running());
  poseSys.Pose().RetryHoldZero(scriptInterface);
  if leaked > 0 {
    CyberfallLog("pose_leak", "\"live\":" + IntToString(leaked) + ",\"state\":\"" + NameToString(stateContext.GetStateMachineCurrentState(n"Locomotion")) + "\"");
  };
  if Equals(stateContext.GetStateMachineCurrentState(n"Locomotion"), n"sprint") {
    CyberfallSlideOf(scriptInterface.GetGame()).sprintSpeed = MaxF(scriptInterface.GetStatsSystem().GetStatValue(Cast<StatsObjectID>(scriptInterface.ownerEntityID), gamedataStatType.MaxSpeed), 0.0);
  };
  if CyberfallSlideOf(scriptInterface.GetGame()).WantsLanding() && this.GetInStateTime() > 0.1 && this.IsTouchingGround(scriptInterface) {
    CyberfallSlideOf(scriptInterface.GetGame()).Landed();
  };
}

@wrapMethod(SlideEvents)
public func OnEnter(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(stateContext, scriptInterface);
  let slide: ref<CfSlide> = CyberfallSlideOf(scriptInterface.GetGame());
  if !slide.enabled {
    return;
  };
  let fromLanding: Bool = slide.WantsLanding();
  let velocity: Vector4 = DefaultTransition.GetLinearVelocity(scriptInterface);
  let now: Float = EngineTime.ToFloat(GameInstance.GetSimTime(scriptInterface.owner.GetGame()));
  slide.Begin(velocity.X, velocity.Y, now, fromLanding);
  CyberfallLog("slide_start", "\"v\":" + CyberfallVec(velocity) + ",\"from_landing\":" + (fromLanding ? "true" : "false") + "," + CyberfallHost(stateContext, scriptInterface, 0.0));
  // A tap in the air doesn't toggle crouch on, so landing into the slide does.
  if fromLanding && scriptInterface.GetActionValue(n"Crouch") <= 0.0 {
    stateContext.SetConditionBoolParameter(n"CrouchToggled", true, true);
  };
}

@wrapMethod(SlideEvents)
protected func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  let slide: ref<CfSlide> = CyberfallSlideOf(scriptInterface.GetGame());
  if !slide.enabled || !slide.active {
    return;
  };
  let velocity: Vector4 = DefaultTransition.GetLinearVelocity(scriptInterface);
  let facing: Vector4 = scriptInterface.executionOwner.GetWorldForward();
  let held: Bool = CyberfallCrouchHeld(stateContext, scriptInterface);
  slide.SetInput(scriptInterface.GetActionValue(n"MoveY"), scriptInterface.GetActionValue(n"MoveX"), facing.X, facing.Y, held);
  let ground: Vector4 = this.CyberfallGroundNormal(scriptInterface);
  let going: Bool = slide.Step(velocity.X, velocity.Y, velocity.Z, ground.X, ground.Y, ground.Z, timeDelta);
  let wanted: Vector4 = slide.velocity;
  CyberfallApplyImpulse(stateContext, wanted - velocity);
  CyberfallLogSeen(stateContext, velocity);
  // Kerenzikov keeps a slow slide going.
  let kerenzikov: Bool = Equals(stateContext.GetStateMachineCurrentState(n"TimeDilation"), n"kerenzikov");
  if !going && !(kerenzikov && held) {
    slide.End();
  };
}

@wrapMethod(SlideEvents)
public func OnExit(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  CyberfallLog("slide_end", "\"v\":" + CyberfallVec(DefaultTransition.GetLinearVelocity(scriptInterface)));
  CyberfallSlideOf(scriptInterface.GetGame()).End();
  wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(SlideEvents)
public func OnForcedExit(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  CyberfallSlideOf(scriptInterface.GetGame()).End();
  wrappedMethod(stateContext, scriptInterface);
}

// Ground normal below V, or zero.
@addMethod(SlideEvents)
private final func CyberfallGroundNormal(scriptInterface: ref<StateGameScriptInterface>) -> Vector4 {
  let hit: TraceResult;
  let position: Vector4 = DefaultTransition.GetPlayerPosition(scriptInterface);
  let from: Vector4 = position + new Vector4(0.0, 0.0, 0.1, 0.0);
  let to: Vector4 = position - new Vector4(0.0, 0.0, 0.5, 0.0);
  if GameInstance.GetSpatialQueriesSystem(scriptInterface.owner.GetGame()).SyncRaycastByCollisionGroup(from, to, n"Static", hit, true, false) {
    return Vector4.Vector3To4(hit.normal);
  };
  return new Vector4(0.0, 0.0, 0.0, 0.0);
}

// Hard and very hard landings become regular ones when the landing slides. Death landings are untouched.
public func CyberfallSlideSoftenLanding(stateContext: ref<StateContext>, game: GameInstance) -> Void {
  let landing: Int32 = stateContext.GetIntParameter(n"LandingType", true);
  if landing != EnumInt(LandingType.Hard) && landing != EnumInt(LandingType.VeryHard) {
    return;
  };
  let slide: ref<CfSlide> = CyberfallSlideOf(game);
  if slide.enabled && slide.WantsLanding() {
    stateContext.SetPermanentIntParameter(n"LandingType", EnumInt(LandingType.Regular), true);
  };
}
