// Step 10 probe: classes for a `cyberfallProbe` locomotion state. They do nothing unless
// dev/cyberfall-probe.yaml is installed and the state is armed (docs/probe.md). Armed with the quest
// fact `cyberfall_probe`, the next fall enters the probe for half a second, logs it, and leaves.

public class CyberfallProbeDecisions extends LocomotionAirDecisions {

  protected const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
    return scriptInterface.GetQuestsSystem().GetFactStr("cyberfall_probe") > 0;
  }

  protected const func ToFall(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
    return this.GetInStateTime() > 0.5;
  }
}

public class CyberfallProbeEvents extends LocomotionAirEvents {

  public func OnEnter(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
    super.OnEnter(stateContext, scriptInterface);
    // One shot: disarm so the next fall is a normal one.
    scriptInterface.GetQuestsSystem().SetFactStr("cyberfall_probe", 0);
    CyberfallLog("probe_enter", "\"pos\":" + CyberfallVec(DefaultTransition.GetPlayerPosition(scriptInterface)) + ",\"v\":" + CyberfallVec(DefaultTransition.GetLinearVelocity(scriptInterface)) + "," + CyberfallHost(stateContext, scriptInterface, 0.0));
  }

  protected func OnExit(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
    CyberfallLog("probe_exit", "\"v\":" + CyberfallVec(DefaultTransition.GetLinearVelocity(scriptInterface)));
    super.OnExit(stateContext, scriptInterface);
  }

  public func OnForcedExit(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
    CyberfallLog("probe_exit", "\"forced\":true,\"v\":" + CyberfallVec(DefaultTransition.GetLinearVelocity(scriptInterface)));
    super.OnForcedExit(stateContext, scriptInterface);
  }
}
