#!/bin/sh
# e1b.sh OUT.csv -> f1 E1b, AirThrusters on a wallrun (dev/asset-proto-thr/README-thr.md "E1b"). Called by run-f1.sh as
#   sh "$F1_HOOKS/e1b.sh" OUT.csv  with HERE (dev/harness), RIG, OUT, F1_WALL exported, cwd $RIG; standalone it defaults HERE to
#   this script's parent dir, RIG to $CF_RIG or /tmp/cf-harness and F1_WALL to 6:0.9:-12:700:100 (clip-test's wall).
# Needs the build with pose mode Thruster (mod/r6/scripts/Cyberfall/ThrusterMode.reds: CyberfallPoseSetting.Thruster = 13,
#   CfPose mode 12) and CyberfallThrusterLegs.archive installed (without the archive the run shows the stock thruster clips).
#   The mod does the state: enter at run start (wrapper cyberfall_thr on, AirThrusterData 0 -> 1 through the PSM interface),
#   leave on every release (StandEnter, state 0, wrapper 0; Fall + StraightToFall next frame if still airborne and not kicked).
# Trial: setpose.sh Thruster, one profiled wallrun at F1_WALL exactly as run-f1.sh's wallrun() (place, prof2.lua, W, LSHIFT,
#   jump, HOLD 2600 ms, release), then 0.4 s + a 1.5 s jog on the landing (gait back after landing). Saves OUT.csv (run-f1
#   judges it: --judge still), <B>.cfev (cfev slice), <B>.txt: pose_thr events (enter via, re-arms, exit cause), run_end
#   cause/dur, pose_leak count, readback, and phases.py over the marks (pre-run, run, post-run, jog: the ranges per phase).
#   Info verdict in <B>.txt: the jog (--judge gait on the cut jog phase).
# Cleanup (trap, every exit): keys up, profiler off, previous pose restored (setpose.sh), Game.CfThrusterRelease (ends CfPose's
#   ownership if any, then StandEnter + state 0 + wrapper 0) or the raw queued calls on a build without it, wrapper-off.sh.
# Exit: 0 when OUT.csv was saved (verdicts are run-f1's; WARNING lines flag a leak), 2 on a harness failure or a build without
#   the Thruster mode.
SELF=$(cd "$(dirname "$0")" && pwd)
HERE=${HERE:-$(cd "$SELF/.." && pwd)}
RIG=${RIG:-${CF_RIG:-/tmp/cf-harness}}
WALL=${F1_WALL:-6:0.9:-12:700:100}
die() { echo "e1b: $*" >&2; exit 2; }
[ -n "$1" ] || die "usage: e1b.sh OUT.csv"
CSV=$1; B=${CSV%.csv}
for f in lua.sh prof-get.sh wrapper-off.sh setpose.sh cfev.sh; do [ -x "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in prof2.lua prof2-sum.py; do [ -f "$HERE/$f" ] || die "missing $HERE/$f"; done
[ -f "$SELF/phases.py" ] || die "missing $SELF/phases.py"
for f in k.sh place.sh; do [ -x "$RIG/$f" ] || die "missing rig script $RIG/$f (run dev/harness/stage.sh)"; done
IFS=: read -r TH DI S0 SPR SP <<EOF
$WALL
EOF
[ -n "$SP" ] || die "bad F1_WALL '$WALL' (THETA:DIST:S0:SPRINT_MS:SPEED%)"
cd "$RIG" || die "no rig dir $RIG"
TXT="$B.txt"; : > "$TXT" || die "cannot write $TXT"
say() { printf '%s\n' "$*" | tee -a "$TXT"; }
SET="local s=Game.GetScriptableSystemsContainer():Get('CyberfallLocal.CyberfallLocalSettings'); if not s then error('no CyberfallLocalSettings') end"
REL="local p=Game.GetPlayer(); if p then if not pcall(function() Game.CfThrusterRelease(p) end) then
  AnimationControllerComponent.PushEvent(p, CName.new('StandEnter'))
  local a=NewObject('AnimFeature_AirThrusterData'); a.state=0; AnimationControllerComponent.ApplyFeature(p, CName.new('AirThrusterData'), a)
  local e=NewObject('AnimWrapperWeightSetter'); e.key=CName.new('cyberfall_thr'); e.value=0.0; p:QueueEvent(e) end end"
PREV=$("$HERE/setpose.sh" --get) || die "cannot read the pose mode"
# the build must know the mode before any input is sent
"$HERE/lua.sh" "local v=Enum.new('CyberfallPoseSetting','Thruster'); if EnumInt(v) ~= 13 then error('no Thruster pose') end; return 'ok'" >/dev/null \
  || die "build without pose mode Thruster (ThrusterMode.reds)"
M="$B.marks"; : > "$M"
mark() { r=$("$HERE/lua.sh" 'return tostring(PF2_N or -1)') || die "lua (mark $1): $r"; echo "$1=${r#OK }" >> "$M"; }

cleanup() {
  "$RIG/k.sh" 'u W' 'u LSHIFT' >/dev/null 2>&1
  "$HERE/lua.sh" "CF_TICK=nil; PF2_HOOK=nil; return 'profiler off'" >/dev/null 2>&1
  "$HERE/setpose.sh" "$PREV" >/dev/null 2>&1 || echo "e1b: WARNING could not restore pose $PREV" >&2
  "$HERE/lua.sh" "$REL; return 'e1b released'" >/dev/null 2>&1 || echo "e1b: WARNING thruster release not confirmed in cleanup" >&2
  "$HERE/wrapper-off.sh" >/dev/null 2>&1 || echo "e1b: WARNING wrapper-off.sh failed in cleanup" >&2
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
"$HERE/wrapper-off.sh" >/dev/null || die "could not clear the wrappers at entry"
"$HERE/setpose.sh" Thruster >/dev/null || die "setpose Thruster failed"
"$HERE/lua.sh" "$SET; s.speedScale=$SP; s:Apply(); return string.format('%.1f', s.speedScale)" >/dev/null || die "cannot set Speed % $SP"
say "== e1b $(date +%H:%M:%S) wall $WALL pose Thruster (was $PREV)"

TAG="e1b-$(date +%H%M%S)-$$"
"$RIG/place.sh" "$TH" "$DI" "$S0" >/dev/null || die "place.sh failed"
"$HERE/cfev.sh" mark start "$TAG" >/dev/null || die "cfev mark start failed"
"$HERE/lua.sh" "$(cat "$HERE/prof2.lua")" >/dev/null || die "prof2.lua did not load"
mark approach
# run-f1.sh wallrun() keys: HOLD 2600 ms after the jump, past the 1.75 s time limit plus the landing
"$RIG/k.sh" 'd W' 's 250' 'd LSHIFT' "s $SPR" 't SPACE 90' 's 2600' 'u W' 'u LSHIFT' 's 400'
mark landed
"$RIG/k.sh" 'd W' 's 1500' 'u W' 's 300'
mark stop
pg=$("$HERE/prof-get.sh" "$CSV"); pgrc=$?
say "   $(basename "$CSV"): $pg (prof-get exit $pgrc)"
[ $pgrc -eq 1 ] && say "   WARNING profiler errors: quarantine $(basename "$CSV")"
sleep 0.5
"$HERE/cfev.sh" mark end "$TAG" >/dev/null || die "cfev mark end failed"
"$HERE/cfev.sh" slice "$TAG" > "$B.cfev" || die "cfev slice failed"
[ $pgrc -eq 2 ] && die "capture not saved"

# events: run, thruster ownership, leaks
say "   runs=$(grep -c '"ev":"run_start"' "$B.cfev") $(grep '"ev":"run_end"' "$B.cfev" | grep -o '"cause":[0-9]*\|"dur":[0-9.]*' | tr '\n' ' ')"
grep '"ev":"pose_thr"' "$B.cfev" | sed 's/^.*"ev":"pose_thr",/   pose_thr /' | tee -a "$TXT"
grep -q '"ev":"pose_thr".*"on":true' "$B.cfev" || say "   WARNING no pose_thr enter logged (mode not 12 at run start, or no run)"
n=$(grep -c '"ev":"pose_thr".*"on":false' "$B.cfev"); e=$(grep -c '"ev":"pose_thr".*"on":true' "$B.cfev")
[ "$n" -ge "$e" ] || say "   WARNING $e thruster enters, $n exits"
grep '"ev":"pose_thr".*"cause":"\(tick\|watch\)"' "$B.cfev" >/dev/null && say "   WARNING thruster ended by a backstop (tick/watch), not a run release"
lk=$(grep -c '"ev":"pose_leak"' "$B.cfev"); [ "$lk" -gt 0 ] && say "   WARNING pose_leak x$lk"
rb=$("$HERE/lua.sh" 'return Game.CfWallrunWrapperState(Game.GetPlayer())'); rb=${rb#OK }
say "   readback: $rb"

# phases: the run block from prof2's running column, plus the hook's marks
python3 -I - "$CSV" "$M" <<'PY' >> "$M.tmp" 2>/dev/null
import sys
rows = [l.split(",") for l in open(sys.argv[1]).read().strip().replace("\n", ";").split(";") if l.count(",") >= 18]
run = [i for i, r in enumerate(rows) if float(r[2]) >= 0.5]
if run:
    print(f"run={run[0]}"); print(f"post_run={run[-1] + 1}")
PY
cat "$M.tmp" >> "$M" 2>/dev/null; rm -f "$M.tmp"
python3 -I "$SELF/phases.py" "$CSV" "$M" --cut landed "$B-jog.csv" >> "$TXT" 2>&1
python3 -I "$HERE/prof2-sum.py" --judge gait "$B-jog.csv" > "$B-jog.sum" 2>&1
say "   jog after landing, gait (info): $(sed -n 2p "$B-jog.sum" | sed 's/.*  //')"
grep -E '^  (approach|run|post_run|landed|stop) ' "$TXT" | cut -c1-140
exit 0
