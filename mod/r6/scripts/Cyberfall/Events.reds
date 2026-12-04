// Event log, one `CFEV {json}` line per significant operation, written with FTLog.
// tools/extract-log turns the lines of whichever game log they land in into JSONL.
// Units: m/s, metres, seconds. A line that commands a velocity carries `v_cmd`; two frames
// later a `v_seen` line carries what the game made of it (a kick that lands twice shows here).

public func CyberfallF(x: Float) -> String {
  return FloatToStringPrec(x, 3);
}

public func CyberfallVec(v: Vector4) -> String {
  return "[" + CyberfallF(v.X) + "," + CyberfallF(v.Y) + "," + CyberfallF(v.Z) + "]";
}

// With Cyberfall.liveLog true (dev/harness/cyberfall-harness.yaml, test rig only) each line is also kept in a
// ring buffer on CyberfallSystem, which the rig's CET mod drains to a file while the game runs.
public func CyberfallLog(ev: String, body: String) -> Void {
  let line: String = "CFEV {\"ev\":\"" + ev + "\"," + body + "}";
  FTLog(line);
  if TweakDBInterface.GetBool(t"Cyberfall.liveLog", false) {
    let sys: ref<CyberfallSystem> = CyberfallSystem.Get(GetGameInstance());
    if IsDefined(sys) {
      sys.PushLine(line);
    };
  };
}

// Stat values the host's own air control reads, the stick, the locomotion state and the frame time.
public func CyberfallHost(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>, dt: Float) -> String {
  let stats: ref<StatsSystem> = scriptInterface.GetStatsSystem();
  let id: StatsObjectID = Cast<StatsObjectID>(scriptInterface.ownerEntityID);
  return "\"state\":\"" + NameToString(stateContext.GetStateMachineCurrentState(n"Locomotion")) + "\""
    + ",\"stick\":[" + CyberfallF(scriptInterface.GetActionValue(n"MoveX")) + "," + CyberfallF(scriptInterface.GetActionValue(n"MoveY")) + "]"
    + ",\"dt\":" + CyberfallF(dt)
    + ",\"host\":{\"max_speed\":" + CyberfallF(stats.GetStatValue(id, gamedataStatType.MaxSpeed))
    + ",\"accel\":" + CyberfallF(stats.GetStatValue(id, gamedataStatType.Acceleration))
    + ",\"decel\":" + CyberfallF(stats.GetStatValue(id, gamedataStatType.Deceleration))
    + ",\"brake\":" + CyberfallF(stats.GetStatValue(id, gamedataStatType.Brake)) + "}";
}

// First call of a session: identifies the build and, by where it lands, the log channel.
public func CyberfallLogSession(stateContext: ref<StateContext>, tweaks: String) -> Void {
  if stateContext.GetBoolParameter(n"cyberfallSessionLogged", true) {
    return;
  };
  stateContext.SetPermanentBoolParameter(n"cyberfallSessionLogged", true, true);
  CyberfallLog("session", "\"build\":\"no-dll\",\"pose\":1,\"tweaks\":\"" + tweaks + "\"");
  CyberfallLog("selftest", CyberfallSelfTest());
}

// kind: 1 run start, 2 kick, 3 slide.
public func CyberfallLogCommand(stateContext: ref<StateContext>, kind: Int32, cmd: Vector4) -> Void {
  stateContext.SetPermanentVectorParameter(n"cyberfallCmd", cmd, true);
  stateContext.SetPermanentIntParameter(n"cyberfallCmdKind", kind, true);
  stateContext.SetPermanentIntParameter(n"cyberfallSeenIn", 2, true);
}

public func CyberfallLogSeen(stateContext: ref<StateContext>, seen: Vector4) -> Void {
  let left: Int32 = stateContext.GetIntParameter(n"cyberfallSeenIn", true);
  if left <= 0 {
    return;
  };
  left -= 1;
  stateContext.SetPermanentIntParameter(n"cyberfallSeenIn", left, true);
  if left == 0 {
    let cmd: Vector4 = stateContext.GetVectorParameter(n"cyberfallCmd", true);
    CyberfallLog("v_seen", "\"kind\":" + IntToString(stateContext.GetIntParameter(n"cyberfallCmdKind", true))
      + ",\"v_cmd\":" + CyberfallVec(cmd) + ",\"v_seen\":" + CyberfallVec(seen));
  };
}
