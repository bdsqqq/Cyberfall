// CyberfallLocal: a separate add-on for Cyberfall Wallrunning 2.0 (Phlompf, Nexus 37776).
// Original code, written for local use. It contains no Cyberfall files and edits none:
// it only calls the plugin natives that Cyberfall's own Natives.reds declares.
//
// 1. Mod Settings page for Cyberfall (replaces the CET + Native Settings menu, which stays uninstalled).
// 2. Dark Future compatibility: Cyberfall never touches stamina, so wallrunning and wall kicks
//    would skip Dark Future's low-hydration and smoking stamina costs. This charges the same
//    sprint and jump costs vanilla charges, through the game's own PlayerStaminaHelpers.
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
  @runtimeProperty("ModSettings.displayName", "Wallrun length (%)")
  @runtimeProperty("ModSettings.description", "How long you can stay on one wall. 100% is Titanfall 2.")
  @runtimeProperty("ModSettings.step", "5.0")
  @runtimeProperty("ModSettings.min", "25.0")
  @runtimeProperty("ModSettings.max", "200.0")
  public let wallLength: Float = 50.0;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Wallrunning")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Wallrun speed (%)")
  @runtimeProperty("ModSettings.description", "How fast you run along a wall. 100% is Titanfall 2.")
  @runtimeProperty("ModSettings.step", "5.0")
  @runtimeProperty("ModSettings.min", "25.0")
  @runtimeProperty("ModSettings.max", "200.0")
  public let wallSpeed: Float = 85.0;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Wallrunning")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Wall kick strength (%)")
  @runtimeProperty("ModSettings.description", "How hard jumping off a wall pushes you. 100% is Titanfall 2.")
  @runtimeProperty("ModSettings.step", "5.0")
  @runtimeProperty("ModSettings.min", "25.0")
  @runtimeProperty("ModSettings.max", "200.0")
  public let kickStrength: Float = 35.0;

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
  @runtimeProperty("ModSettings.displayName", "Titanfall air control after a wall")
  @runtimeProperty("ModSettings.description", "After a wallrun or wall kick, holding the stick forward in the air adds no more speed once you are fast, as in Titanfall 2. Turn off for the base game's air control, which keeps accelerating.")
  public let airLimit: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Sliding")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Momentum slide")
  @runtimeProperty("ModSettings.description", "Titanfall-style slide: keeps your speed, and crouching into a landing slides. Off is the base game's slide.")
  public let slideEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Sliding")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Slide speed (%)")
  @runtimeProperty("ModSettings.description", "How much speed a slide adds. 100% is Titanfall 2.")
  @runtimeProperty("ModSettings.step", "5.0")
  @runtimeProperty("ModSettings.min", "25.0")
  @runtimeProperty("ModSettings.max", "200.0")
  public let slideSpeed: Float = 100.0;

  @runtimeProperty("ModSettings.mod", "Cyberfall")
  @runtimeProperty("ModSettings.category", "Dark Future")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Wallrun and wall kick use stamina costs")
  @runtimeProperty("ModSettings.description", "Charges the game's sprint cost every frame of a wallrun and its jump cost on each wall kick, so Dark Future's low-hydration and smoking penalties apply. Costs are zero in the base game.")
  public let staminaCosts: Bool = true;

  private let kickCharged: Bool = false;
  private let applied: Bool = false;

  public static func Get(game: GameInstance) -> ref<CyberfallLocalSettings> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(NameOf<CyberfallLocalSettings>()) as CyberfallLocalSettings;
  }

  // Push every setting into the plugin. Cyberfall's own CET menu did this on init and on each change.
  public func Apply() -> Void {
    CyberfallWallSetSettings(this.wallEnabled, this.needsPerk,
      this.wallLength / 100.0, this.wallSpeed / 100.0, this.kickStrength / 100.0, this.cameraTilt / 100.0);
    CyberfallWallSetAirLimit(this.airLimit);
    CyberfallSlideSetSettings(this.slideEnabled, this.slideSpeed / 100.0);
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
    if !this.staminaCosts || !this.wallEnabled || !IsDefined(player) {
      return;
    };
    let running: Bool = CyberfallWallIsRunning();
    if running {
      this.kickCharged = false;
      if !RPGManager.HasStatFlag(player, gamedataStatType.IsSprintStaminaFree) {
        PlayerStaminaHelpers.ModifyStamina(player, -PlayerStaminaHelpers.GetSprintStaminaCost());
      };
    };
    let kicked: Bool = CyberfallWallEnded() == 1;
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
