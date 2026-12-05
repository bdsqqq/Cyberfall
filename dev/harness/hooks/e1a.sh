#!/bin/sh
# e1a.sh OUT.csv -> f1 E1a, AirThrusters ground probe, script only (dev/asset-proto-thr/README-thr.md "E1a"). Called by
#   run-f1.sh as  sh "$F1_HOOKS/e1a.sh" OUT.csv  with HERE (dev/harness), RIG, OUT, F1_WALL exported, cwd $RIG; runs standalone
#   too (HERE defaults to this script's parent dir, RIG to $CF_RIG or /tmp/cf-harness). Pose and wall are not used: V on flat
#   ground, unarmed, Pose Off (run-f1 sets it). Needs CyberfallThrusterLegs.archive installed for the held-legs captures.
# Three prof2.lua captures, each from a fresh place.sh at F1_E1A_PLACE ("THETA:DIST:S0", default 0:2.5:-12: parallel to the
#   test wall, 2.5 m off it. UNVERIFIED that ~40 m ahead of that spot is clear: each sprint covers ~30-40 m):
#   1 control  <B>-ctl.csv   no wrapper. state 0, then state 1 in the NEXT lua call (the edge may need a sampled 0), stand
#              1.0 s, sprint ~2.8 s, stop; then StandEnter + state 0, stand 0.6 s, jog 1.5 s (gait back?).
#   2 held     OUT.csv       wrapper cyberfall_thr on, state 0 / 1, stand 1.0 s, sprint; wrapper OFF ~1.2 s into the sprint,
#              back ON ~1.2 s later (does the swap apply mid-state, or only on the next entry?), sprint on ~2.3 s, stop.
#              run-f1 judges this file (--judge sprint: the last 2.0 s of the sprint = after the wrapper came back on).
#   3 exit     <B>-exit.csv  StandEnter + state 0 + wrapper 0 (the README exit), stand 0.5 s, jog 2.0 s.
#   Phases: every action's lua call also returns prof2's row count (PF2_N), written as NAME=ROW to <B>-<capture>.marks;
#   hooks/phases.py prints per-phase and last-1.0-s ranges (hipsRel p2p, foot-hips z range and mean, knee flexion range) into
#   <B>.txt, plus "entered" (did the feet move off the standing pose when state 1 was written) for 1 and 2.
#   Info verdicts (prof2-sum.py) in <B>.txt: control sprint (--judge sprint on the cut sprint phase), exit jog (--judge gait).
# Helpers: Game.CfThrState / CfThrWrapper / CfThrusterExit (mod/r6/scripts/Cyberfall/ThrusterMode.reds); each falls back to
#   the raw queued call (ApplyFeature / AnimWrapperWeightSetter / PushEvent, the same events) on a build without them, and
#   <B>.txt records which path ran.
# Cleanup (trap, every exit): keys up, profiler off, StandEnter + AirThrusterData.state 0 + cyberfall_thr 0 (vanilla pushes
#   StandEnter on every stand entry, so pushing it on the ground is routine), wrapper-off.sh.
# Exit: 0 when the held capture was saved (OUT.csv; verdicts are run-f1's), 2 on a harness failure (no OUT.csv to judge).
SELF=$(cd "$(dirname "$0")" && pwd)
HERE=${HERE:-$(cd "$SELF/.." && pwd)}
RIG=${RIG:-${CF_RIG:-/tmp/cf-harness}}
PLACE=${F1_E1A_PLACE:-0:2.5:-12}
die() { echo "e1a: $*" >&2; exit 2; }
[ -n "$1" ] || die "usage: e1a.sh OUT.csv"
CSV=$1; B=${CSV%.csv}
for f in lua.sh prof-get.sh wrapper-off.sh; do [ -x "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in prof2.lua prof2-sum.py; do [ -f "$HERE/$f" ] || die "missing $HERE/$f"; done
[ -f "$SELF/phases.py" ] || die "missing $SELF/phases.py"
for f in k.sh place.sh; do [ -x "$RIG/$f" ] || die "missing rig script $RIG/$f (run dev/harness/stage.sh)"; done
IFS=: read -r PTH PDI PS0 <<EOF
$PLACE
EOF
[ -n "$PS0" ] || die "bad F1_E1A_PLACE '$PLACE' (THETA:DIST:S0)"
cd "$RIG" || die "no rig dir $RIG"
TXT="$B.txt"; : > "$TXT" || die "cannot write $TXT"
say() { printf '%s\n' "$*" | tee -a "$TXT"; }

# Lua helpers prepended to every call: helper first, raw queued call when the build lacks it. E1A_PATH notes which ran.
L="local p=Game.GetPlayer(); if not p then error('no player') end
local function st(v) if not pcall(function() Game.CfThrState(p, v) end) then local a=NewObject('AnimFeature_AirThrusterData'); a.state=v; AnimationControllerComponent.ApplyFeature(p, CName.new('AirThrusterData'), a); E1A_PATH='raw' end end
local function wr(on) if not pcall(function() Game.CfThrWrapper(p, on) end) then local e=NewObject('AnimWrapperWeightSetter'); e.key=CName.new('cyberfall_thr'); e.value=on and 1.0 or 0.0; p:QueueEvent(e); E1A_PATH='raw' end end
local function ex() if not pcall(function() Game.CfThrusterExit(p) end) then AnimationControllerComponent.PushEvent(p, CName.new('StandEnter')); st(0); wr(false); E1A_PATH='raw' end end
local function n() return tostring(PF2_N or -1) end"
# act MARKS NAME 'lua body' -> runs the body, appends NAME=<rows so far> to MARKS (the body runs before the count is read)
act() {
  r=$("$HERE/lua.sh" "$L
$3
return n()") || die "lua ($2): $r"
  echo "$2=${r#OK }" >> "$1"
}
loadprof() { "$HERE/lua.sh" "E1A_PATH='helper'; $(cat "$HERE/prof2.lua")" >/dev/null || die "prof2.lua did not load"; }
getprof() {
  pg=$("$HERE/prof-get.sh" "$1"); pgrc=$?
  say "   $(basename "$1"): $pg (prof-get exit $pgrc)"
  [ $pgrc -eq 1 ] && say "   WARNING profiler errors: quarantine $(basename "$1")"
  return $pgrc
}
place() { "$RIG/place.sh" "$PTH" "$PDI" "$PS0" >/dev/null || die "place.sh failed"; }
path() { r=$("$HERE/lua.sh" 'return tostring(E1A_PATH)'); say "   helper path: ${r#OK }"; }

cleanup() {
  "$RIG/k.sh" 'u W' 'u LSHIFT' >/dev/null 2>&1
  "$HERE/lua.sh" "CF_TICK=nil; PF2_HOOK=nil; $L
ex(); st(0); wr(false); return 'e1a cleanup'" >/dev/null 2>&1 || echo "e1a: WARNING thruster exit not confirmed in cleanup" >&2
  "$HERE/wrapper-off.sh" >/dev/null 2>&1 || echo "e1a: WARNING wrapper-off.sh failed in cleanup" >&2
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
"$HERE/wrapper-off.sh" >/dev/null || die "could not clear the wrappers at entry"
"$HERE/lua.sh" "$L
st(0); return 'armed'" >/dev/null || die "cannot write AirThrusterData"
say "== e1a $(date +%H:%M:%S) place $PLACE"

# ---- 1 control: stock thruster clips, no wrapper ----
M="$B-ctl.marks"; : > "$M"
place; loadprof
act "$M" ctl_idle "wr(false); st(0)"
"$RIG/k.sh" 's 600'
act "$M" ctl_enter "st(1)"
"$RIG/k.sh" 's 1000'
act "$M" ctl_sprint ""
"$RIG/k.sh" 'd W' 's 250' 'd LSHIFT' 's 2800' 'u W' 'u LSHIFT' 's 300'
act "$M" ctl_exit "ex()"
"$RIG/k.sh" 's 600'
act "$M" ctl_jog ""
"$RIG/k.sh" 'd W' 's 1500' 'u W' 's 300'
getprof "$B-ctl.csv"; [ $? -eq 2 ] && die "control capture not saved"
path
python3 -I "$SELF/phases.py" "$B-ctl.csv" "$M" --entered ctl_idle ctl_enter --cut ctl_sprint "$B-ctl-sprint.csv" >> "$TXT" 2>&1
python3 -I "$HERE/prof2-sum.py" --judge sprint "$B-ctl-sprint.csv" > "$B-ctl-sprint.sum" 2>&1
say "   control sprint (info): $(sed -n 2p "$B-ctl-sprint.sum" | sed 's/.*  //')"

# ---- 2 held: wrapper on, enter, sprint, wrapper off/on mid-state (OUT.csv, judged by run-f1) ----
M="$B.marks"; : > "$M"
place; loadprof
act "$M" held_idle "st(0)"
act "$M" held_wrap "wr(true)"
"$RIG/k.sh" 's 400'
act "$M" held_enter "st(1)"
"$RIG/k.sh" 's 1000'
act "$M" held_sprint ""
"$RIG/k.sh" 'd W' 's 250' 'd LSHIFT' 's 1200'
act "$M" toggle_off "wr(false)"
"$RIG/k.sh" 's 1200'
act "$M" toggle_on "wr(true)"
"$RIG/k.sh" 's 2300' 'u W' 'u LSHIFT' 's 300'
act "$M" held_stop ""
getprof "$CSV"; [ $? -eq 2 ] && die "held capture not saved"
path
python3 -I "$SELF/phases.py" "$CSV" "$M" --entered held_wrap held_enter >> "$TXT" 2>&1

# ---- 3 exit: StandEnter + state 0 + wrapper 0, then jog ----
M="$B-exit.marks"; : > "$M"
loadprof
act "$M" exit_stand "ex()"
"$RIG/k.sh" 's 500'
act "$M" exit_jog ""
"$RIG/k.sh" 'd W' 's 2000' 'u W' 's 300'
getprof "$B-exit.csv"; [ $? -eq 2 ] && say "   WARNING exit capture not saved"
python3 -I "$SELF/phases.py" "$B-exit.csv" "$M" >> "$TXT" 2>&1
python3 -I "$HERE/prof2-sum.py" --judge gait "$B-exit.csv" > "$B-exit.sum" 2>&1
say "   exit jog gait (info): $(sed -n 2p "$B-exit.sum" | sed 's/.*  //')"
rb=$("$HERE/lua.sh" 'local ok,s=pcall(function() return Game.CfWallrunWrapperState(Game.GetPlayer()) end); return ok and tostring(s) or "no readback"')
say "   readback: ${rb#OK }"
grep -E '^  (ctl_|held_|toggle_|exit_|entered)' "$TXT" | grep -v '^  *tail' | cut -c1-140
exit 0
