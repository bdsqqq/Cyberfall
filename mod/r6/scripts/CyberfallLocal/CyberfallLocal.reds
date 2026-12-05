// CyberfallLocal: the Mod Settings page for Cyberfall, plus Dark Future compatibility.
//
// 1. Mod Settings page "Cyberfall" (controller friendly; no CET overlay).
// 2. Dark Future: wallrunning and wall kicks would skip Dark Future's low-hydration and smoking
//    stamina costs, so this always charges the sprint cost each wallrun frame and the jump cost on
//    each kick, through the game's own PlayerStaminaHelpers (both are zero in the base game).
module CyberfallLocal

public class CyberfallLocalSettings extends ScriptableSystem {

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Wallrunning")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Wallrunning")
  @runtimeProperty("ModSettings.description", "Turn wallrunning on or off.")
  public let wallEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Wallrunning")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Requires Air Dash perk")
  @runtimeProperty("ModSettings.description", "Only wallrun once the Air Dash perk (Reflexes) is fully bought. Turn off to wallrun from the start.")
  public let needsPerk: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Wallrunning")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Speed (%)")
  @runtimeProperty("ModSettings.description", "Scales the wallrun, the wall kick and the slide boost together. 100% is the tuned feel.")
  @runtimeProperty("ModSettings.step", "5.0")
  @runtimeProperty("ModSettings.min", "25.0")
  @runtimeProperty("ModSettings.max", "200.0")
  public let speedScale: Float = 100.0;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Wallrunning")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Camera tilt (%)")
  @runtimeProperty("ModSettings.description", "How far the camera leans away from the wall. 0% turns it off.")
  @runtimeProperty("ModSettings.step", "5.0")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "200.0")
  public let cameraTilt: Float = 100.0;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Wallrunning")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Body pose")
  @runtimeProperty("ModSettings.description", "What V's legs and hand do on a wall. D keeps both feet planted on the wall (default). G hides the legs. The Clip modes need the dev asset-proto archive (dev/asset-proto), Thruster the dev thruster archive (dev/asset-proto-thr). Cycle swaps pose every few runs and names it on screen, for testing.")
  @runtimeProperty("ModSettings.displayValues.Cycle", "Cycle (test)")
  @runtimeProperty("ModSettings.displayValues.Off", "A: off")
  @runtimeProperty("ModSettings.displayValues.Fall", "B: hover pose")
  @runtimeProperty("ModSettings.displayValues.Step", "C: slow glide")
  @runtimeProperty("ModSettings.displayValues.Glide", "D: skate (fixed feet)")
  @runtimeProperty("ModSettings.displayValues.Orient", "E: slow glide + foot angle")
  @runtimeProperty("ModSettings.displayValues.Sink", "F: slow glide + gentle sink")
  @runtimeProperty("ModSettings.displayValues.Hide", "G: hide legs")
  @runtimeProperty("ModSettings.displayValues.SlidePose", "H: slide stance + pinned feet")
  @runtimeProperty("ModSettings.displayValues.Clip", "Clip (wrapper)")
  @runtimeProperty("ModSettings.displayValues.ClipLegs", "Clip legs only (wrapper)")
  @runtimeProperty("ModSettings.displayValues.ClipIK", "Clip + skate feet (wrapper)")
  @runtimeProperty("ModSettings.displayValues.ClipHold", "Clip hold: slide float from jump")
  @runtimeProperty("ModSettings.displayValues.Thruster", "Thruster trap (dev, wrapper)")
  public let poseMode: CyberfallPoseSetting = CyberfallPoseSetting.Glide;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Sliding")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Momentum slide")
  @runtimeProperty("ModSettings.description", "Titanfall-style slide: keeps your speed, and crouching into a landing slides. Off is the base game's slide.")
  public let slideEnabled: Bool = true;

  private let kickCharged: Bool = false;
  private let applied: Bool = false;

  public static func Get(game: GameInstance) -> ref<CyberfallLocalSettings> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(NameOf<CyberfallLocalSettings>()) as CyberfallLocalSettings;
  }

  // Push every setting into CyberfallSystem. Called on attach and on each Mod Settings change.
  public func Apply() -> Void {
    let sys: ref<CyberfallSystem> = CyberfallSystem.Get(this.GetGameInstance());
    if IsDefined(sys) {
      sys.SetSettings(this.wallEnabled, this.needsPerk, this.speedScale / 100.0, this.cameraTilt / 100.0, this.slideEnabled, this.poseMode);
    };
  }

  // Mod Settings values may not be loaded when the system attaches, so the first locomotion
  // frame of a session pushes them too. Cheap flag check afterwards.
  public func EnsureApplied() -> Void {
    if !this.applied {
      this.applied = true;
      this.Apply();
    };
  }

  // Called every air frame from the locomotion update.
  public func ChargeStamina(player: ref<PlayerPuppet>) -> Void {
    if !this.wallEnabled || !IsDefined(player) {
      return;
    };
    let wall: ref<CfWall> = CyberfallWallOf(player.GetGame());
    let running: Bool = wall.Running();
    if running {
      this.kickCharged = false;
      if !RPGManager.HasStatFlag(player, gamedataStatType.IsSprintStaminaFree) {
        PlayerStaminaHelpers.ModifyStamina(player, -PlayerStaminaHelpers.GetSprintStaminaCost());
      };
    };
    let kicked: Bool = wall.Ended() == 1;
    if kicked && !this.kickCharged {
      this.kickCharged = true;
      PlayerStaminaHelpers.ModifyStamina(player, -PlayerStaminaHelpers.GetJumpStaminaCost());
    } else if !kicked && !running {
      this.kickCharged = false;
    };
  }

  @if(ModuleExists("ModSettingsModule"))
  private func OnAttach() -> Void {
    ModSettings.RegisterListenerToClass(this);
    ModSettings.RegisterListenerToModifications(this);
    this.Apply();
  }

  @if(!ModuleExists("ModSettingsModule"))
  private func OnAttach() -> Void {
    this.Apply();
  }

  @if(ModuleExists("ModSettingsModule"))
  public func OnModSettingsChange() -> Void {
    this.Apply();
  }

  @if(ModuleExists("ModSettingsModule"))
  private func OnDetach() -> Void {
    ModSettings.UnregisterListenerToClass(this);
    ModSettings.UnregisterListenerToModifications(this);
  }

  @if(!ModuleExists("ModSettingsModule"))
  private func OnDetach() -> Void {
  }
}

@wrapMethod(LocomotionEventsTransition)
public func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  let owner: ref<GameObject> = scriptInterface.executionOwner;
  if IsDefined(owner) {
    let settings: ref<CyberfallLocalSettings> = CyberfallLocalSettings.Get(owner.GetGame());
    if IsDefined(settings) {
      settings.EnsureApplied();
    };
  };
  wrappedMethod(timeDelta, stateContext, scriptInterface);
}

@wrapMethod(LocomotionAirEvents)
protected func OnUpdate(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  let owner: ref<GameObject> = scriptInterface.executionOwner;
  if IsDefined(owner) {
    let settings: ref<CyberfallLocalSettings> = CyberfallLocalSettings.Get(owner.GetGame());
    if IsDefined(settings) {
      settings.ChargeStamina(owner as PlayerPuppet);
    };
  };
}
