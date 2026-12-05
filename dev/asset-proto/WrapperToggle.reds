// SUPERSEDED (5 Dec): the mod now carries this toggle (mod/r6/scripts/Cyberfall/Pose.reds: CfWallrunLegsWrapper,
// CfWallrunLegsOnlyWrapper, CfWallrunWrapperSet) and the Clip pose modes wire it in. Do NOT copy this file into r6/scripts:
// the global names would collide. Kept as the original reference for the call sites below.
//
// dev prototype, NOT in mod/r6/scripts: copy into r6/scripts/Cyberfall/ only for the asset-route test.
// Toggles the anim wrapper that gates archive/pc/mod/CyberfallWallrunLegs.archive.xl. Same event vanilla and UTPP use
// (utpp_body.reds UTPPSetFootTpp): AnimWrapperWeightSetter queued on the player.
//
// Call sites (Cyberfall fork, current tree):
//   on:  Wallrun.reds, in CyberfallWallUpdate where `wall.Started()` calls `pose.BeginRun(mode, ...)` (about line 226):
//          CfWallrunLegsWrapper(player, true);
//   off: Pose.reds `CfPose.Release(player)` (about line 648). Every exit already funnels there: Wallrun.reds run end
//        (about 249), OnExit/OnForcedExit (55, 65), the guards at 120/172/178, System.reds settings change (167), and
//        the Tick backstop (Pose.reds about 723) when a run stops without a release. Put the call next to ShowLegs():
//          CfWallrunLegsWrapper(player, false);
// Clearing an already-clear wrapper is harmless, so the off call needs no state.

// Which set to select while running: n"cyberfall_wallrun" (hips + legs still) or n"cyberfall_wallrun_legs" (legs only,
// vanilla hips bob). Use one at a time; both sets carry the same clip names at the same priority.
public func CfWallrunLegsWrapperName() -> CName {
  return n"cyberfall_wallrun";
}

public func CfWallrunLegsWrapper(player: ref<PlayerPuppet>, on: Bool) -> Void {
  if !IsDefined(player) {
    return;
  };
  let evt: ref<AnimWrapperWeightSetter> = new AnimWrapperWeightSetter();
  evt.key = CfWallrunLegsWrapperName();
  evt.value = on ? 1.0 : 0.0;
  player.QueueEvent(evt);
  if !on {
    // clear the other variant too, so switching CfWallrunLegsWrapperName between builds never leaves one stuck on.
    let other: ref<AnimWrapperWeightSetter> = new AnimWrapperWeightSetter();
    other.key = Equals(evt.key, n"cyberfall_wallrun") ? n"cyberfall_wallrun_legs" : n"cyberfall_wallrun";
    other.value = 0.0;
    player.QueueEvent(other);
  };
}

// CET console equivalent for a hand test without recompiling (UTPP-style global; needs this file compiled):
//   Game.CfWallrunLegsWrapper(Game.GetPlayer(), true)
