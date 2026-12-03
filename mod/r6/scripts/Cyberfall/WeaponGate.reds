// Weapons on a wall follow the perks that gate them while sliding:
// Dexterity to shoot, Reload Mania to reload. Without them the weapon lowers for the run,
// the same as in a slide. The checks read the same stat flags the game reads for sliding,
// so anything else that grants those flags (cyberware, mods) opens the wall too.

public func CyberfallWallBlocksShooting(owner: ref<GameObject>) -> Bool {
  return CyberfallWallOf(owner.GetGame()).Running() && !RPGManager.HasStatFlag(owner, gamedataStatType.CanWeaponShootWhileSliding);
}

public func CyberfallWallBlocksReload(owner: ref<GameObject>) -> Bool {
  return CyberfallWallOf(owner.GetGame()).Running() && !RPGManager.HasStatFlag(owner, gamedataStatType.CanWeaponReloadWhileSliding);
}

// Ready/not-ready polls this each frame, so a run lowers the weapon and the end of one raises it.
@wrapMethod(WeaponReadyListenerTransition)
protected final const func IsWeaponReadyToShoot(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if CyberfallWallBlocksShooting(scriptInterface.executionOwner) {
    return false;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// Manual reload.
@wrapMethod(ReloadDecisions)
protected final const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if CyberfallWallBlocksReload(scriptInterface.executionOwner) {
    return false;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// Reload on an empty magazine.
@wrapMethod(NoAmmoDecisions)
protected final const func ToReload(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if CyberfallWallBlocksReload(scriptInterface.executionOwner) {
    return false;
  };
  return wrappedMethod(stateContext, scriptInterface);
}

// A reload already under way is cut off when the run starts, like sliding does.
public func CyberfallInterruptReloadOnWall(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  if !CyberfallWallOf(scriptInterface.GetGame()).Started() || !CyberfallWallBlocksReload(scriptInterface.executionOwner) {
    return;
  };
  let psm: ref<AllBlackboardDefinitions> = GetAllBlackboardDefs();
  if scriptInterface.localBlackboard.GetInt(psm.PlayerStateMachine.RightWeapon) == 2 || scriptInterface.localBlackboard.GetInt(psm.PlayerStateMachine.LeftWeapon) == 2 {
    stateContext.SetTemporaryBoolParameter(n"TryInterruptReload", true, true);
  };
}
