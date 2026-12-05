#!/bin/sh
# run-f1.sh -> the f1 rig session (/tmp/cf-research/f1/plan.md, "decision tree"), in order:
#   H0   Off re-baseline on a >=1.5 s wallrun, x2 (prof2.lua, early/late/air windows), fingerprint.py on the first
#   E1a  AirThrusters ground probe   -> hook $F1_HOOKS/e1a.sh, skipped unless the f2b artifacts and the hook exist
#   E1b  AirThrusters wallrun        -> hook $F1_HOOKS/e1b.sh, same
#   E2a  AnimFeature_PlayerMovement readback (e2a.lua), info only
#   E2b  standing speed probe: control (no writer), CET writer (no delay, 0.001, 0.02), redscript writers 1-4 standing,
#        writer 5 (air tail, + SetVerticalSpeed -3) on a wallrun
#   E3a  sickLocomotion wrapper switched on mid-stride while walking slowly (e3a.lua)
#   clip clip-test.sh $F1_CLIP_MODES (its own default modes when unset); F1_CLIP=0 skips it
# Each step saves f1-<step>.csv (prof2 frames; wallrun steps also f1-<step>.cfev) in $OUT and prints one summary line; a
# results table ends the run. Mac side, game at the test wall, V on foot and unarmed, Pose and Speed % are restored on exit.
#
# Needs: the build with LocoProbe.reds (Game.CfLocoWriterState) and CfWallrunWrapperState; cyberfall-harness.yaml with the
# Cyberfall.locoWriter keys in r6/tweaks/Cyberfall/; cfharness with Cyberfall.liveLog; dev/harness/stage.sh run first.
# Without LocoProbe the redscript E2b writers are skipped (the CET ones still run).
#
# Run length (H0): every Off run in the rig's logs (/tmp/cf-harness/r23-off.cfev and others) ends with cause 4 (wall lost) at
#   ~9.7 m along the wall, ~1.08 s, with HOLD 1900 ms already past the 1.75 s time limit. So a longer HOLD alone does not help:
#   the run must START earlier along the wall (S0 further back, or a steeper THETA so the grab comes sooner), or run slower
#   (Speed %). F1_WALLS is a ladder of "THETA:DIST:S0:SPRINT_MS:SPEED%" tried in order; the first whose profiled run is
#   >= 1.5 s is used for every later wallrun step. Default: 6:0.9:-12:700:100 (clip-test's), 6:0.9:-16:700:100,
#   10:0.9:-16:700:100, 6:0.9:-12:700:65. UNVERIFIED that the wall extends past S0=-12; Speed % below 100 changes the run's
#   speed (and maybe the clips), so a result on it is marked in the table. None reaching 1.5 s: H0 is SHORT and the last
#   config is kept.
# Env: CF_RIG (rig dir, default /tmp/cf-harness), CF_F1_OUT (default $RIG/f1-MMDD-HHMM), F1_WALLS, F1_HOOKS (default
#   /tmp/cf-research/f2b/hooks), F1_PINNED (prof2-sum --pinned for wallrun steps, default none), F1_WALK_KEY (walk toggle,
#   default LALT: UNVERIFIED binding; a wrong one shows as E3a SHORT "not a slow walk"), F1_CLIP_MODES, F1_CLIP (1).
# Hooks: sh "$F1_HOOKS/e1X.sh" OUT.csv with HERE, RIG, OUT, F1_WALL exported. The hook drives the trial (prof2.lua loaded
#   by it), saves the frames with "$HERE/prof-get.sh" OUT.csv, and exits 0; run-f1 then judges the csv (E1a --judge sprint,
#   E1b --judge still). Any cleanup the hook needs (state 0, cyberfall_thr wrapper 0) is its own; run-f1's cleanup also
#   queues AirThrusterData.state 0 and cyberfall_thr 0.
# Exit: 0 session completed (verdicts are in the table, not the status); 2 preflight or harness failure; 4 completed but a
#   run left a wrapper/hold, logged pose_leak, or the cleanup could not confirm a restore.
HERE=$(cd "$(dirname "$0")" && pwd)
RIG=${CF_RIG:-/tmp/cf-harness}
HOOKS=${F1_HOOKS:-/tmp/cf-research/f2b/hooks}
WALLS=${F1_WALLS:-6:0.9:-12:700:100 6:0.9:-16:700:100 10:0.9:-16:700:100 6:0.9:-12:700:65}
PINNED=${F1_PINNED:-none}
WALK=${F1_WALK_KEY:-LALT}
die() { echo "run-f1: $*" >&2; exit 2; }
# preflight: every dependency before any input is sent
for f in lua.sh cfev.sh prof-get.sh setpose.sh wrapper-off.sh clip-test.sh; do [ -x "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in prof2.lua prof2-sum.py fingerprint.py e2a.lua e2b-cet.lua e3a.lua e2b-0.lua e2b-1.lua e2b-2.lua e2b-3.lua e2b-4.lua e2b-5.lua; do
  [ -f "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in k.sh look.sh place.sh lua.sh; do [ -x "$RIG/$f" ] || die "missing rig script $RIG/$f (run dev/harness/stage.sh)"; done
command -v python3 >/dev/null || die "python3 not found"
for w in $WALLS; do
  case "$w" in *:*:*:*:*) ;; *) die "bad F1_WALLS entry '$w' (THETA:DIST:S0:SPRINT_MS:SPEED%)";; esac
done
cd "$RIG" || die "no rig dir $RIG"
r=$("$HERE/lua.sh" 'if not Game.GetPlayer() then error("no player") end; return Game.CfWallrunWrapperState(Game.GetPlayer())') \
  || die "game/harness not ready or build without CfWallrunWrapperState: $r"
echo "preflight ok: $r"
PROBE=1
r=$("$HERE/lua.sh" 'local f=TweakDB:GetFlat("Cyberfall.locoWriter"); if f==nil then error("no Cyberfall.locoWriter flat") end; return Game.CfLocoWriterState(Game.GetPlayer())') \
  || { PROBE=0; echo "preflight: redscript writer probe unavailable ($r): E2b writers 1-5 will be skipped"; }
[ $PROBE -eq 1 ] && echo "preflight probe: $r"
SET="local s=Game.GetScriptableSystemsContainer():Get('CyberfallLocal.CyberfallLocalSettings'); if not s then error('no CyberfallLocalSettings') end"
PREV_SPEED=$("$HERE/lua.sh" "$SET; return string.format('%.1f', s.speedScale)") || die "cannot read Speed %: $PREV_SPEED"
PREV_SPEED=${PREV_SPEED#OK }
PREV=$("$HERE/setpose.sh" --get) || die "cannot read the pose mode"
OUT=${CF_F1_OUT:-$RIG/f1-$(date +%m%d-%H%M)}
mkdir -p "$OUT" || die "cannot create $OUT"
RES="$OUT/results.txt"; : > "$RES"
LEAK=0
cleanup() {
  ok=1
  "$RIG/k.sh" 'u W' 'u LSHIFT' >/dev/null 2>&1
  "$HERE/lua.sh" "CF_TICK=nil; PF2_HOOK=nil; PF2_MARK=false
local p=Game.GetPlayer(); if p then
  local e=NewObject('AnimWrapperWeightSetter'); e.key=CName.new('sickLocomotion'); e.value=0.0; p:QueueEvent(e)
  local t=NewObject('AnimWrapperWeightSetter'); t.key=CName.new('cyberfall_thr'); t.value=0.0; p:QueueEvent(t)
  local a=NewObject('AnimFeature_AirThrusterData'); a.state=0; AnimationControllerComponent.ApplyFeature(p, CName.new('AirThrusterData'), a)
end
pcall(function() TweakDB:SetFlat('Cyberfall.locoWriter', 0); TweakDB:SetFlat('Cyberfall.locoSetVz', false) end)
return 'f1 hooks off'" >/dev/null 2>&1 || { echo "run-f1: WARNING could not clear CF_TICK / sickLocomotion / thrusters" >&2; ok=0; }
  if [ $PROBE -eq 1 ]; then
    w=$("$HERE/lua.sh" 'return tostring(TweakDB:GetFlat("Cyberfall.locoWriter"))') ; case "$w" in "OK 0") ;;
      *) echo "run-f1: WARNING Cyberfall.locoWriter not confirmed 0 ($w)" >&2; ok=0;; esac
  fi
  "$HERE/lua.sh" "$SET; s.speedScale=$PREV_SPEED; s:Apply(); return s.speedScale" >/dev/null || { echo "run-f1: WARNING Speed % not restored to $PREV_SPEED" >&2; ok=0; }
  "$HERE/setpose.sh" "$PREV" >/dev/null || { echo "run-f1: WARNING could not restore pose $PREV" >&2; ok=0; }
  "$HERE/wrapper-off.sh" || { echo "run-f1: WARNING wrapper clear NOT confirmed: run wrapper-off.sh by hand" >&2; ok=0; }
  "$RIG/look.sh" 0 >/dev/null 2>&1
  [ $ok -eq 1 ] || CLEAN_FAIL=1
}
CLEAN_FAIL=0
on_exit() { rc=$?; trap - EXIT; cleanup; [ $rc -eq 0 ] && [ $CLEAN_FAIL -ne 0 ] && rc=4; exit $rc; }
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
"$HERE/wrapper-off.sh" >/dev/null || die "could not clear the wrappers at entry"
"$HERE/setpose.sh" Off >/dev/null || die "setpose Off failed"
"$RIG/look.sh" 0 >/dev/null
TS=$(date +%H%M%S)

result() { printf '%-12s| %-8s| %s\n' "$1" "$2" "$3" >> "$RES"; printf '== %-10s %-8s %s\n' "$1" "$2" "$3"; }
# f1sum STEP JUDGE CSV [extra prof2-sum args] -> runs prof2-sum.py, saves f1-STEP.sum, sets V (verdict) and D (detail)
f1sum() {
  s=$1; j=$2; c=$3; shift 3
  python3 -I "$HERE/prof2-sum.py" --judge "$j" "$@" "$c" > "$OUT/f1-$s.sum" 2>&1
  V=$(sed -n 2p "$OUT/f1-$s.sum" | sed 's/.*  //'); [ -n "$V" ] || V=ERROR
  D=$(grep -E '^  (run|early|late|all|sprint|within|SHORT|no )' "$OUT/f1-$s.sum" | grep -v '^  window' | sed 's/^  *//' | tr -s ' ' | paste -sd ';' -)
}
speed() { "$HERE/lua.sh" "$SET; s.speedScale=$1; s:Apply(); return string.format('%.1f', s.speedScale)" >/dev/null || die "cannot set Speed % $1"; }
loadprof() { "$HERE/lua.sh" "$(cat "$HERE/prof2.lua")" >/dev/null || die "prof2.lua did not load"; }
getprof() {
  pg=$("$HERE/prof-get.sh" "$1"); pgrc=$?
  [ $pgrc -eq 1 ] && echo "   WARNING profiler errors: $pg"
  [ $pgrc -eq 2 ] && die "prof-get failed: $pg"
}
checkclear() {
  rb=$("$HERE/lua.sh" 'return Game.CfWallrunWrapperState(Game.GetPlayer())') || die "readback failed: $rb"
  rb=${rb#OK }
  case "$rb" in "wallrun=0.000 legs=0.000 owned=false hold=false zero_pending=false"*) ;;
    *) echo "   WARNING wrapper/hold not clear after $1: $rb"; LEAK=1;; esac
  [ -f "$2" ] && grep -q '"ev":"pose_leak"' "$2" && { echo "   WARNING pose_leak logged in $1"; LEAK=1; }
}
# wallrun STEP [WALL] -> one profiled wallrun at the chosen wall config; f1-STEP.csv + f1-STEP.cfev
wallrun() {
  st=$1; w=${2:-$WALL}
  IFS=: read -r th di s0 spr sp <<EOF
$w
EOF
  speed "$sp"
  "$RIG/place.sh" "$th" "$di" "$s0" >/dev/null || die "place.sh failed"
  "$HERE/cfev.sh" mark start "$TS-$st" >/dev/null || die "cfev mark start $st failed"
  loadprof
  # HOLD 2600 ms after the jump: past the 1.75 s time limit plus the landing
  "$RIG/k.sh" 'd W' 's 250' 'd LSHIFT' "s $spr" 't SPACE 90' 's 2600' 'u W' 'u LSHIFT' 's 400'
  getprof "$OUT/f1-$st.csv"
  sleep 0.5
  "$HERE/cfev.sh" mark end "$TS-$st" >/dev/null || die "cfev mark end $st failed"
  "$HERE/cfev.sh" slice "$TS-$st" > "$OUT/f1-$st.cfev" || die "cfev slice $st failed"
  RUNINFO="runs=$(grep -c '"ev":"run_start"' "$OUT/f1-$st.cfev") $(grep -o '"cause":[0-9]*\|"dur":[0-9.]*' "$OUT/f1-$st.cfev" | tr '\n' ' ')"
  checkclear "$st" "$OUT/f1-$st.cfev"
}
# stand STEP SECONDS -> profile V standing still at the test spot
stand() {
  sleep "$2"
  getprof "$OUT/f1-$1.csv"
}
rundur() { sed -n 's/^  run \([0-9.]*\) s.*/\1/p' "$1" | head -1; }

# ---- H0: re-baseline Off, pick a wall config with a >=1.5 s run ----
WALL=""
for w in $WALLS; do
  wallrun h0-probe "$w"
  f1sum h0-probe still "$OUT/f1-h0-probe.csv" --pinned "$PINNED"
  d=$(rundur "$OUT/f1-h0-probe.sum"); echo "   H0 wall $w: run ${d:-none} s, $RUNINFO"
  WALL=$w
  python3 -c "import sys; sys.exit(0 if float('${d:-0}') >= 1.5 else 1)" && break
done
mv -f "$OUT/f1-h0-probe.csv" "$OUT/f1-h0a.csv"; mv -f "$OUT/f1-h0-probe.cfev" "$OUT/f1-h0a.cfev"; mv -f "$OUT/f1-h0-probe.sum" "$OUT/f1-h0a.sum"
case "$WALL" in *:100) WTAG="wall $WALL";; *) WTAG="wall $WALL (Speed% != 100)";; esac
export F1_WALL="$WALL" HERE RIG OUT
f1sum h0a still "$OUT/f1-h0a.csv" --pinned "$PINNED" --export-run "$OUT/f1-h0a-run.csv"
result H0a "$V" "$WTAG; $D"
wallrun h0b; f1sum h0b still "$OUT/f1-h0b.csv" --pinned "$PINNED"
result H0b "$V" "$RUNINFO; $D"
BODY=$("$HERE/lua.sh" 'local ok,g=pcall(function() local n=Game.GetPlayer():GetResolvedGenderName(); return n.value or Game.NameToString(n) end); return (ok and g=="Male") and "male" or "female"')
BODY=${BODY#OK }; case "$BODY" in male|female) ;; *) BODY=female;; esac
TOOLS="$HERE/../asset-proto/tools"
if [ -s "$OUT/f1-h0a-run.csv" ] && [ -f "$TOOLS/fk.py" ]; then
  python3 -I "$HERE/fingerprint.py" "$OUT/f1-h0a-run.csv" "$BODY" --tools "$TOOLS" > "$OUT/f1-h0a.fingerprint" 2>&1
  fw=$(sed -n 's/^foot winner \([A-Za-z0-9_]*\) .*/\1/p' "$OUT/f1-h0a.fingerprint")
  case "$fw" in
    fpp_*) fam="ground gait (Ground state)";;
    jump_loop_*|fall_loop) fam="fall loop (Jump/fall)";;
    jump_*|fall_jog) fam="jump entry (Jump, pre-fall)";;
    thrusters_*) fam="thrusters";;
    "") fam="no winner (see f1-h0a.fingerprint)";;
    *) fam="other";;
  esac
  result H0-fp INFO "$BODY: foot winner ${fw:-none} -> $fam; $(grep '^foot winner' "$OUT/f1-h0a.fingerprint" | cut -c1-120)"
else
  result H0-fp SKIP "no running frames exported or no $TOOLS/fk.py"
fi

# ---- E1a / E1b: AirThrusters (hooks from the f2b agent) ----
for e in e1a e1b; do
  if [ ! -d /tmp/cf-research/f2b/asset-proto-thr ]; then result "$e" SKIP "f2b artifacts not found (/tmp/cf-research/f2b/asset-proto-thr)"; continue; fi
  if [ ! -f "$HOOKS/$e.sh" ]; then result "$e" SKIP "no hook $HOOKS/$e.sh (f2b artifacts present but not wired)"; continue; fi
  echo "== $e: hook $HOOKS/$e.sh"
  sh "$HOOKS/$e.sh" "$OUT/f1-$e.csv"; hrc=$?
  if [ $hrc -ne 0 ]; then result "$e" ERROR "hook exited $hrc"; continue; fi
  if [ "$e" = e1a ]; then f1sum "$e" sprint "$OUT/f1-$e.csv"; else f1sum "$e" still "$OUT/f1-$e.csv" --pinned "$PINNED"; fi
  result "$e" "$V" "$D"
  checkclear "$e" ""
done

# ---- E2a: readback ----
r=$("$HERE/lua.sh" "$(cat "$HERE/e2a.lua")"); printf '%s\n' "$r" > "$OUT/f1-e2a.txt"
result E2a INFO "$(printf '%s' "$r" | cut -c1-200) (full: f1-e2a.txt)"

# ---- E2b: standing speed probe ----
"$RIG/place.sh" 6 0.9 -12 >/dev/null || die "place.sh failed"
speed 100
sleep 1.0
loadprof; stand e2b-ctl 3
f1sum e2b-ctl moving "$OUT/f1-e2b-ctl.csv" --skip 0.5; result E2b-ctl "$V" "control, no writer (expect FAIL = idle <= 0.02); $D"
for d in 0 0.001 0.02; do
  st=e2b-cet-$d
  loadprof
  r=$("$HERE/lua.sh" "E2B_DELAY=$d; E2B_INAIR=nil; E2B_VZ=nil; $(cat "$HERE/e2b-cet.lua")") || { result "$st" ERROR "$r"; "$HERE/lua.sh" 'CF_TICK=nil; PF2_HOOK=nil' >/dev/null; continue; }
  stand "$st" 3
  n=$("$HERE/lua.sh" 'PF2_HOOK=nil; return tostring(E2B_N)'); n=${n#OK }
  f1sum "$st" moving "$OUT/f1-$st.csv" --skip 0.5; result "$st" "$V" "CET ApplyFeature delay=$d writes=$n; $D"
done
if [ $PROBE -eq 1 ]; then
  for n in 1 2 3 4; do
    st=e2b-rs$n
    loadprof
    r=$("$HERE/lua.sh" "$(cat "$HERE/e2b-$n.lua")") || { result "$st" ERROR "$r"; continue; }
    stand "$st" 3
    rb=$("$HERE/lua.sh" 'local s=Game.CfLocoWriterState(Game.GetPlayer()); TweakDB:SetFlat("Cyberfall.locoWriter", 0); return s'); rb=${rb#OK }
    f1sum "$st" moving "$OUT/f1-$st.csv" --skip 0.5; result "$st" "$V" "redscript writer $n; probe $rb; $D"
  done
  # writer 5 writes only in air frames: run it on a wallrun with SetVerticalSpeed(-3) too (the E2c write minus fall=1)
  r=$("$HERE/lua.sh" "TweakDB:SetFlat('Cyberfall.locoSetVz', true); $(cat "$HERE/e2b-5.lua")") || r="ERR $r"
  case "$r" in OK*)
    wallrun e2b-rs5
    rb=$("$HERE/lua.sh" 'local s=Game.CfLocoWriterState(Game.GetPlayer()); TweakDB:SetFlat("Cyberfall.locoWriter", 0); TweakDB:SetFlat("Cyberfall.locoSetVz", false); return s'); rb=${rb#OK }
    f1sum e2b-rs5 still "$OUT/f1-e2b-rs5.csv" --pinned "$PINNED"
    result E2b-rs5 "$V" "air-tail writer + vz -3 on a wallrun ($WTAG); $RUNINFO; probe $rb; $D";;
  *) result E2b-rs5 ERROR "$r";; esac
else
  result E2b-rs SKIP "build without LocoProbe.reds or harness yaml without Cyberfall.locoWriter"
fi

# ---- E3a: sickLocomotion mid-stride ----
"$RIG/place.sh" 6 2.5 -12 >/dev/null || die "place.sh failed"
speed 100
loadprof
"$RIG/k.sh" "t $WALK 60" 'd W' 's 1600'
r=$("$HERE/lua.sh" "E3A_VALUE=1.0; $(cat "$HERE/e3a.lua")") || echo "   WARNING e3a.lua: $r"
"$RIG/k.sh" 's 1600' 'u W' "t $WALK 60" 's 300'
"$HERE/lua.sh" "E3A_VALUE=0.0; $(cat "$HERE/e3a.lua")" >/dev/null
getprof "$OUT/f1-e3a.csv"
f1sum e3a switch "$OUT/f1-e3a.csv"; result E3a "$V" "walk key $WALK; $D"

# ---- clip-test modes ----
if [ "${F1_CLIP:-1}" = 1 ]; then
  echo "== clip-test.sh ${F1_CLIP_MODES:-(default modes)}"
  CF_CLIP_OUT="$OUT/clip" "$HERE/clip-test.sh" ${F1_CLIP_MODES:-} > "$OUT/f1-clip.log" 2>&1; crc=$?
  tail -n 12 "$OUT/f1-clip.log"
  case $crc in 0) cv=PASS;; 1) cv=FAIL;; 3) cv=SHORT;; 4) cv=LEAK; LEAK=1;; *) cv=ERROR;; esac
  result clip "$cv" "clip-test.sh exit $crc (log f1-clip.log, profiles in clip/)"
  "$HERE/setpose.sh" Off >/dev/null
else
  result clip SKIP "F1_CLIP=0"
fi

echo
echo "== f1 results ($OUT)"
printf '%-12s| %-8s| %s\n' step verdict detail
cat "$RES"
[ $LEAK -ne 0 ] && { echo "run-f1: a run left a wrapper/hold or logged pose_leak (see WARNING lines)"; exit 4; }
exit 0
