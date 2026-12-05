#!/bin/sh
# run-f1.sh -> the f1 rig session's ACQUISITION steps (/tmp/cf-research/f1/plan.md, "decision tree"), in order. It collects
# and scores trials; it does not branch on results or stage E2c/E3b (that is the plan's decision tree, done by hand).
#   H0   Off re-baseline on a >=1.5 s wallrun, x2 (prof2.lua, early/late/air windows), fingerprint.py on the first
#   E1a  AirThrusters ground probe   -> hook $F1_HOOKS/e1a.sh (preflighted; SKIP when hooks or f2b artifacts are absent)
#   E1b  AirThrusters wallrun        -> hook $F1_HOOKS/e1b.sh, same
#   E2a  AnimFeature_PlayerMovement readback (e2a.lua), diagnostic only
#   E2b  standing speed probe: control (no writer), CET writer (no delay, 0.001, 0.02), redscript writers 1-4 standing,
#        writer 5 (Running() wallrun air tail, + SetVerticalSpeed -3) on a wallrun, and 5f (same + graph float fall=1)
#   gait recovery check after the writer steps: a short sprint on the ground must show a normal stride (--judge gait)
#   E3a  sickLocomotion wrapper switched on mid-stride while walking slowly (e3a.lua), plus a SHAM trial (mark only)
#   clip clip-test.sh $F1_CLIP_MODES (its own default modes when unset); F1_CLIP=0 skips it
#
# Writer isolation (fail closed): the locoWriter is disarmed and verified by readback (e2b-0.lua: flat 0, probe armed=0)
#   at start, before H0, before the no-writer control and after every writer step; a failed verification aborts the session
#   (exit 2) rather than running later steps with a writer possibly live. Writers are armed by e2b-N.lua, which errors
#   unless the flat AND the probe's arm took; LocoProbe.reds then also enforces scope (1-4 standing, 5 Running wallrun),
#   a game-side deadline, and a generation check on writer 4's delayed callback.
# Acquisition: every trial's CSV is removed before the trial and written atomically by prof-get.sh; prof-get exit 1 (sampler
#   errors), 2 (fetch/IO), 4 (status lost) mark the trial ERROR and it is not scored; 3 (no frames) is NO DATA. Every key
#   command and placement is checked. The run directory is new per session: $CF_F1_OUT/<nonce> (nonce = date + pid), never
#   reused; CFEV tags are <nonce>-<step>-<attempt>, unique per attempt, and every H0 attempt is kept (f1-h0-1.*, f1-h0-2.*, ...).
#
# Needs: the build with LocoProbe.reds (Game.CfLocoWriterArm/Disarm/State) and CfWallrunWrapperState; cyberfall-harness.yaml
# with Cyberfall.liveLog and the Cyberfall.locoWriter keys in r6/tweaks/Cyberfall/; cfharness; dev/harness/stage.sh run first.
# Without LocoProbe the redscript E2b writers are skipped (the CET ones still run).
#
# Run length (H0): every Off run in the rig's logs ends with cause 4 (wall lost) at ~9.7 m along the wall, ~1.08 s. F1_WALLS
#   is a ladder of "THETA:DIST:S0:SPRINT_MS:SPEED%" tried in order; the first whose run lasts >= 1.5 s ELAPSED (prof2-sum.py
#   coverage line, exact) is used for every later wallrun step. Default: 6:0.9:-12:700:100, 6:0.9:-16:700:100,
#   10:0.9:-16:700:100, 6:0.9:-12:700:65. UNVERIFIED that the wall extends past S0=-12; Speed % below 100 is marked in the
#   table. None reaching 1.5 s: H0a is NO COVERAGE (not FAIL) and the steps that need a qualifying run say so.
# Env: CF_RIG (rig dir, default /tmp/cf-harness; made absolute), CF_F1_OUT (parent of the run dir, default $RIG/f1),
#   F1_WALLS, F1_HOOKS (default dev/harness/hooks next to this script), F1_PINNED (prof2-sum --pinned for wallrun steps,
#   default none), F1_WALK_KEY (walk toggle, default LALT: UNVERIFIED binding; a wrong one shows as E3a NOT WALKING),
#   F1_CLIP_MODES, F1_CLIP (1).
# Hooks: sh "$F1_HOOKS/e1X.sh" OUT.csv with HERE, RIG, OUT, F1_WALL exported. The hook drives the trial (prof2.lua loaded by
#   it), saves the frames with "$HERE/prof-get.sh" OUT.csv, cleans up its own state (AirThrusterData.state 0, cyberfall_thr 0)
#   even on error, and exits 0. run-f1 then judges the csv (E1a --judge sprint, E1b --judge still) and checks the wrappers.
#   A missing hook is SKIP when the f2b artifacts are absent too, ERROR when the artifacts exist but the hook does not.
# Exit: 0 session completed with every trial acquired (verdicts are in the table, not the status); 2 preflight or harness
#   failure: a trial ERROR (acquisition, key, placement, writer arm/disarm, summarizer), or a cleanup step failed; 4 completed
#   without harness errors but a run left a wrapper/hold, logged pose_leak, or clip-test reported a leak.
# One instance at a time: the command channel is a singleton. The traps cannot repair SIGKILL or a dead game.
case "$0" in /*) SELF=$0;; *) SELF=$(pwd)/$0;; esac
HERE=$(cd "$(dirname "$SELF")" && pwd)
RIG=$(cd "${CF_RIG:-/tmp/cf-harness}" 2>/dev/null && pwd) || { echo "run-f1: no rig dir ${CF_RIG:-/tmp/cf-harness}" >&2; exit 2; }
HOOKS=${F1_HOOKS:-$HERE/hooks}
case "$HOOKS" in /*) ;; *) HOOKS=$(pwd)/$HOOKS;; esac
WALLS=${F1_WALLS:-6:0.9:-12:700:100 6:0.9:-16:700:100 10:0.9:-16:700:100 6:0.9:-12:700:65}
PINNED=${F1_PINNED:-none}
WALK=${F1_WALK_KEY:-LALT}
F2B=/tmp/cf-research/f2b/asset-proto-thr
die() { echo "run-f1: $*" >&2; exit 2; }
# ---- preflight: every dependency before any input is sent ----
for f in lua.sh cfev.sh prof-get.sh setpose.sh wrapper-off.sh clip-test.sh; do [ -x "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in prof2.lua prof2-sum.py fingerprint.py e2a.lua e2b-cet.lua e3a.lua e2b-0.lua e2b-1.lua e2b-2.lua e2b-3.lua e2b-4.lua e2b-5.lua; do
  [ -f "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in k.sh look.sh place.sh lua.sh; do [ -x "$RIG/$f" ] || die "missing rig script $RIG/$f (run dev/harness/stage.sh)"; done
command -v python3 >/dev/null || die "python3 not found"
for w in $WALLS; do
  case "$w" in *:*:*:*:*) ;; *) die "bad F1_WALLS entry '$w' (THETA:DIST:S0:SPRINT_MS:SPEED%)";; esac
done
HOOKS_OK=none
if [ -d "$F2B" ]; then
  if [ -f "$HOOKS/e1a.sh" ] && [ -f "$HOOKS/e1b.sh" ]; then
    for h in e1a e1b; do sh -n "$HOOKS/$h.sh" || die "hook $HOOKS/$h.sh does not parse"; done
    HOOKS_OK=yes
  else
    HOOKS_OK=missing
    echo "run-f1: ERROR f2b artifacts present but hooks missing in $HOOKS (need e1a.sh and e1b.sh): E1a/E1b will be ERROR" >&2
  fi
else
  echo "run-f1: SKIP E1a/E1b: f2b artifacts not found ($F2B)"
fi
TOOLS="$HERE/../asset-proto/tools"
[ -f "$TOOLS/fk.py" ] || echo "run-f1: note: no $TOOLS/fk.py: the H0 fingerprint will be SKIP"
cd "$RIG" || die "no rig dir $RIG"
r=$("$HERE/lua.sh" 'if not Game.GetPlayer() then error("no player") end; return Game.CfWallrunWrapperState(Game.GetPlayer())') \
  || die "game/harness not ready or build without CfWallrunWrapperState: $r"
echo "preflight ok: $r"
r=$("$HERE/lua.sh" 'local v=TweakDB:GetFlat("Cyberfall.liveLog"); if v ~= true then error("Cyberfall.liveLog is "..tostring(v)) end; return "liveLog on"') \
  || die "CFEV live log not enabled (cyberfall-harness.yaml): $r"
# zero the writer flat FIRST, whatever the build (an older LocoProbe without Arm/Disarm would still obey a live flat)
r=$("$HERE/lua.sh" "$(cat "$HERE/e2b-0.lua")") || die "cannot verify Cyberfall.locoWriter off at start: $r"
echo "preflight writer: ${r#OK }"
PROBE=1
case "$r" in *"no flat"*) PROBE=0;; esac
if [ $PROBE -eq 1 ]; then
  r=$("$HERE/lua.sh" 'return Game.CfLocoWriterState(Game.GetPlayer())') || PROBE=0
  case "$r" in *" armed=0 "*) ;; *) PROBE=0;; esac
fi
[ $PROBE -eq 1 ] || echo "preflight: redscript writer probe (with arm/disarm) unavailable ($r): E2b writers 1-5 will be skipped"
[ $PROBE -eq 1 ] && echo "preflight probe: $r"
SET="local s=Game.GetScriptableSystemsContainer():Get('CyberfallLocal.CyberfallLocalSettings'); if not s then error('no CyberfallLocalSettings') end"
# exact snapshot (%.17g round-trips a double), restored and compared exactly
PREV_SPEED=$("$HERE/lua.sh" "$SET; return string.format('%.17g', s.speedScale)") || die "cannot read Speed %: $PREV_SPEED"
PREV_SPEED=${PREV_SPEED#OK }
PREV=$("$HERE/setpose.sh" --get) || die "cannot read the pose mode"
NONCE=$(date +%m%d-%H%M%S)-$$
OUT=${CF_F1_OUT:-$RIG/f1}/$NONCE
case "$OUT" in /*) ;; *) OUT=$(pwd)/$OUT;; esac
[ -e "$OUT" ] && die "run dir $OUT already exists"
mkdir -p "$OUT" || die "cannot create $OUT"
RES="$OUT/results.txt"; : > "$RES"
echo "run dir $OUT"
LEAK=0; HERR=0; KEYS_DOWN=0; WALK_TOGGLED=0; CLEAN_FAIL=0

# disarm: fail-closed verification of the writer (flat 0 + probe armed=0) and the CET hook. Returns 1 on any doubt.
disarm() {
  d=$("$HERE/lua.sh" "PF2_HOOK=nil; $(cat "$HERE/e2b-0.lua")"); drc=$?
  [ $drc -eq 0 ] || { echo "   disarm FAILED ($1): $d" >&2; return 1; }
  case "$d" in *"no flat"*) [ $PROBE -eq 1 ] && { echo "   disarm FAILED ($1): flat vanished: $d" >&2; return 1; };; esac
  echo "   disarm ok ($1): ${d#OK }"
  return 0
}
mustdisarm() { disarm "$1" || die "writer not verified off ($1): aborting so no later step runs with a live writer"; }

# cleanup: every step independent; each failure recorded, none skips the others. Writer first.
cleanup() {
  ok=1
  disarm cleanup >/dev/null 2>&1 || { echo "run-f1: WARNING writer disarm not verified at cleanup" >&2; ok=0; }
  keys 'u W' 'u LSHIFT' 'u S' >/dev/null 2>&1 || { echo "run-f1: WARNING key release failed" >&2; ok=0; }
  if [ $WALK_TOGGLED -eq 1 ]; then
    keys "t $WALK 60" >/dev/null 2>&1 && WALK_TOGGLED=0 || { echo "run-f1: WARNING walk toggle ($WALK) may still be on" >&2; ok=0; }
  fi
  "$HERE/lua.sh" "CF_TICK=nil; PF2_HOOK=nil; PF2_MARK=false; return 'tick off'" >/dev/null 2>&1 \
    || { echo "run-f1: WARNING could not clear CF_TICK" >&2; ok=0; }
  "$HERE/lua.sh" "local p=Game.GetPlayer(); if not p then error('no player') end
for _,k in ipairs({'sickLocomotion','cyberfall_thr'}) do local e=AnimWrapperWeightSetter.new(); e.key=CName.new(k); e.value=0.0; p:QueueEvent(e) end
return 'queued'" >/dev/null 2>&1 || { echo "run-f1: WARNING could not queue sickLocomotion/cyberfall_thr 0" >&2; ok=0; }
  "$HERE/lua.sh" "local p=Game.GetPlayer(); if not p then error('no player') end
local a=NewObject('AnimFeature_AirThrusterData'); a.state=0; AnimationControllerComponent.ApplyFeature(p, CName.new('AirThrusterData'), a); return 'queued'" \
    >/dev/null 2>&1 || { echo "run-f1: WARNING could not queue AirThrusterData.state 0" >&2; ok=0; }
  sp=$("$HERE/lua.sh" "$SET; s.speedScale=$PREV_SPEED; s:Apply(); if s.speedScale ~= $PREV_SPEED then error('readback '..string.format('%.17g', s.speedScale)) end; return 'ok'") \
    || { echo "run-f1: WARNING Speed % not restored exactly to $PREV_SPEED ($sp)" >&2; ok=0; }
  "$HERE/setpose.sh" "$PREV" >/dev/null 2>&1 || { echo "run-f1: WARNING could not restore pose $PREV" >&2; ok=0; }
  wo=$("$HERE/wrapper-off.sh" 2>&1) || { echo "run-f1: WARNING wrapper-off.sh failed: $wo" >&2; ok=0; }
  rb=$("$HERE/lua.sh" 'return Game.CfWallrunWrapperState(Game.GetPlayer())' 2>/dev/null); rb=${rb#OK }
  # thruster fields (builds with ThrusterMode.reds) must be clear too: a dirty one breaks the prefix match below
  case "$rb" in *" thr="*) case "$rb" in *" thr=0.000 thr_owned=false"*) ;; *) rb="THRUSTER NOT CLEAR: $rb";; esac;; esac
  case "$rb" in "wallrun=0.000 legs=0.000 owned=false hold=false zero_pending=false"*) ;;
    *) echo "run-f1: WARNING wrapper readback not clear after cleanup: $rb" >&2; ok=0;; esac
  lk=$("$RIG/look.sh" 0 2>&1); lrc=$?
  case "$lrc:$lk" in 0:*"gave up"*|[1-9]*) echo "run-f1: WARNING camera pitch not restored (exit $lrc): $lk" >&2; ok=0;; esac
  [ $ok -eq 1 ] || CLEAN_FAIL=1
}
on_exit() {
  rc=$?; trap - EXIT INT TERM; cleanup
  if [ $rc -eq 0 ] || [ $rc -eq 4 ]; then
    [ $HERR -ne 0 ] && rc=2
    [ $CLEAN_FAIL -ne 0 ] && { echo "run-f1: cleanup could not confirm every restore (WARNING lines above)" >&2; rc=2; }
  fi
  exit $rc
}
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# release -> after a failed trial: let go of movement keys and undo the walk toggle, so the next step starts clean
release() {
  keys 'u W' 'u LSHIFT' 'u S' >/dev/null 2>&1 || { echo "   WARNING key release failed" >&2; HERR=1; }
  KEYS_DOWN=0
  if [ $WALK_TOGGLED -eq 1 ]; then keys "t $WALK 60" >/dev/null 2>&1 && WALK_TOGGLED=0 || { echo "   WARNING walk untoggle failed" >&2; HERR=1; }; fi
  "$HERE/lua.sh" 'CF_TICK=nil; PF2_HOOK=nil; PF2_MARK=false; return "off"' >/dev/null 2>&1 || HERR=1
}
# keys CMD... -> k.sh's protocol with a checked transport: k.sh's own exit status is its trailing sleep, which masks an ssh
#   failure, so the commands are sent here (same host/fifo as $RIG/k.sh) and the wait is computed the same way.
keys() {
  for c in "$@"; do printf '%s\n' "$c"; done | ssh -o BatchMode=yes bdsqqq@lgo-z2e 'cat > /tmp/h/cmd.fifo'; krc=$?
  [ $krc -eq 0 ] || { echo "   keys: ssh/fifo failed (exit $krc): $*" >&2; return 1; }
  ms=0
  for c in "$@"; do
    set -- $c
    case "$1" in s) ms=$((ms + $2));; t) ms=$((ms + ${3:-60} + 5));; esac
  done
  python3 -c "import time; time.sleep($ms/1000.0 + 0.15)"
  return 0
}
# place THETA DIST S0 -> place.sh, then verify V is within 1.0 m of the requested spot (same geometry as place.sh)
place() {
  want=$(python3 -c "
import sys; th, d, s0 = map(float, sys.argv[1:4]); n = (-0.83, 0.56); t = (0.56, 0.83); o = (-1115.3, 435.1); import os; off = float(os.environ.get('CF_WALL_OFF', '0'))
print(f'{o[0] + t[0]*s0 + n[0]*(d-0.64+off):.3f} {o[1] + t[1]*s0 + n[1]*(d-0.64+off):.3f}')" "$1" "$2" "$3") || return 1
  "$RIG/place.sh" "$1" "$2" "$3" >/dev/null || { echo "   place.sh failed" >&2; return 1; }
  set -- $want
  pr=$("$HERE/lua.sh" "local v=Game.GetPlayer():GetWorldPosition(); local d=math.sqrt((v.x-($1))^2+(v.y-($2))^2); if d>1.0 then error(string.format('V is %.2f m from the spot', d)) end; return string.format('%.2f m', d)") \
    || { echo "   placement not confirmed: $pr" >&2; return 1; }
  return 0
}
"$HERE/wrapper-off.sh" >/dev/null || die "could not clear the wrappers at entry"
"$HERE/setpose.sh" Off >/dev/null || die "setpose Off failed"
"$RIG/look.sh" 0 >/dev/null || die "look.sh failed"
[ $PROBE -eq 1 ] && mustdisarm start

result() { printf '%-12s| %-12s| %s\n' "$1" "$2" "$3" >> "$RES"; printf '== %-10s %-12s %s\n' "$1" "$2" "$3"; }
herr() { HERR=1; result "$1" ERROR "$2"; release; return 0; }
# f1sum STEP JUDGE CSV [extra prof2-sum args] -> runs prof2-sum.py, saves f1-STEP.sum, sets V (verdict), D (detail),
#   COV (coverage line), SRC (summarizer exit). 0/1/3 are verdicts; anything else (2, crash) is a harness ERROR.
f1sum() {
  s=$1; j=$2; c=$3; shift 3
  python3 -I "$HERE/prof2-sum.py" --judge "$j" "$@" "$c" > "$OUT/f1-$s.sum" 2>&1; SRC=$?
  V=$(sed -n 2p "$OUT/f1-$s.sum" | sed 's/.*  //')
  COV=$(sed -n 's/^  coverage //p' "$OUT/f1-$s.sum" | head -1)
  D=$(grep -E '^  (coverage|run |early|late|all|sprint|gait|within|real|sham|steady|standing|probe|quality)' "$OUT/f1-$s.sum" \
    | grep -v '^  window' | sed 's/^  *//' | tr -s ' ' | paste -sd ';' -)
  case $SRC in 0|1|3) [ -n "$V" ] || { V=ERROR; HERR=1; };; *) V=ERROR; HERR=1; D="prof2-sum.py exit $SRC: $(tail -n 2 "$OUT/f1-$s.sum" | tr '\n' ' ')";; esac
}
speed() {
  "$HERE/lua.sh" "$SET; s.speedScale=$1; s:Apply(); if math.abs(s.speedScale-($1))>1e-6 then error('readback '..s.speedScale) end; return 'ok'" >/dev/null
}
loadprof() { "$HERE/lua.sh" "$(cat "$HERE/prof2.lua")" >/dev/null; }
# getprof CSV -> sets PG (status line) and PGOK (1 when the CSV is clean and may be scored). The CSV was removed by prof-get.
getprof() {
  PG=$("$HERE/prof-get.sh" "$1" 2>&1); pgrc=$?
  case $pgrc in
    0) PGOK=1;;
    3) PGOK=1;;  # empty file: prof2-sum reports NO DATA
    1) PGOK=0; echo "   ERROR sampler errors, trial quarantined: $PG" >&2;;
    *) PGOK=0; echo "   ERROR prof-get exit $pgrc: $PG" >&2;;
  esac
  printf '%s\n' "prof-get exit $pgrc: $PG" >> "$OUT/trials.log"
  [ $PGOK -eq 1 ]
}
checkclear() {
  rb=$("$HERE/lua.sh" 'return Game.CfWallrunWrapperState(Game.GetPlayer())') || { echo "   readback failed after $1: $rb"; HERR=1; return 1; }
  rb=${rb#OK }
  # thruster fields (builds with ThrusterMode.reds) must be clear too: a dirty one breaks the prefix match below
  case "$rb" in *" thr="*) case "$rb" in *" thr=0.000 thr_owned=false"*) ;; *) rb="THRUSTER NOT CLEAR: $rb";; esac;; esac
  case "$rb" in "wallrun=0.000 legs=0.000 owned=false hold=false zero_pending=false"*) ;;
    *) echo "   WARNING wrapper/hold not clear after $1: $rb"; LEAK=1;; esac
  [ -n "$2" ] && [ -f "$2" ] && grep -q '"ev":"pose_leak"' "$2" && { echo "   WARNING pose_leak logged in $1"; LEAK=1; }
  return 0
}
# wallrun STEP ATTEMPT [WALL] [ARMCMD] -> one profiled wallrun; f1-STEP.csv + f1-STEP.cfev; returns 1 on any acquisition
#   error (TERR holds the reason). ARMCMD (a lua chunk) runs after placement and speed, right before the input.
wallrun() {
  st=$1; at=$2; w=${3:-$WALL}; arm=$4; TERR=""; RUNINFO=""
  tag="$NONCE-$st-$at"
  rm -f "$OUT/f1-$st.csv" "$OUT/f1-$st.cfev"
  IFS=: read -r th di s0 spr sp <<EOF
$w
EOF
  speed "$sp" || { TERR="cannot set Speed % $sp"; return 1; }
  place "$th" "$di" "$s0" || { TERR="placement failed"; return 1; }
  "$HERE/cfev.sh" mark start "$tag" >/dev/null || { TERR="cfev mark start $tag failed"; return 1; }
  loadprof || { TERR="prof2.lua did not load"; return 1; }
  if [ -n "$arm" ]; then
    a=$("$HERE/lua.sh" "$arm") || { TERR="arm failed: $a"; "$HERE/prof-get.sh" "$OUT/f1-$st.aborted.csv" >/dev/null 2>&1; return 1; }
    echo "   armed: ${a#OK }"
  fi
  KEYS_DOWN=1
  # HOLD 2600 ms after the jump: past the 1.75 s time limit plus the landing
  keys 'd W' 's 250' 'd LSHIFT' "s $spr" 't SPACE 90' 's 2600' 'u W' 'u LSHIFT' 's 400' || { TERR="key input failed"; return 1; }
  KEYS_DOWN=0
  getprof "$OUT/f1-$st.csv"; g=$?
  sleep 0.5
  "$HERE/cfev.sh" mark end "$tag" >/dev/null || { TERR="cfev mark end $tag failed"; return 1; }
  "$HERE/cfev.sh" slice "$tag" > "$OUT/f1-$st.cfev" 2>>"$OUT/trials.log" || { TERR="cfev slice $tag failed"; return 1; }
  RUNINFO="tag=$tag runs=$(grep -c '"ev":"run_start"' "$OUT/f1-$st.cfev") $(grep -o '"cause":[0-9]*\|"dur":[0-9.]*' "$OUT/f1-$st.cfev" | tr '\n' ' ')"
  checkclear "$st" "$OUT/f1-$st.cfev"
  [ $g -eq 0 ] || { TERR="acquisition: $PG"; return 1; }
  return 0
}
# stand STEP SECONDS -> profile V standing still at the test spot
stand() { rm -f "$OUT/f1-$1.csv"; sleep "$2"; getprof "$OUT/f1-$1.csv"; }

# ---- H0: re-baseline Off, pick a wall config with a >=1.5 s run; every attempt kept ----
WALL=""; H0Q=0; at=0; H0SEL=""
for w in $WALLS; do
  at=$((at + 1))
  if ! wallrun "h0-$at" "$at" "$w"; then herr "H0-try$at" "wall $w: $TERR"; continue; fi
  f1sum "h0-$at" still "$OUT/f1-h0-$at.csv" --pinned "$PINNED" --qualify 1.5
  echo "   H0 attempt $at wall $w: coverage $COV; verdict $V; $RUNINFO"
  printf 'h0 attempt %s wall %s tag %s coverage %s verdict %s\n' "$at" "$w" "$NONCE-h0-$at-$at" "$COV" "$V" >> "$OUT/trials.log"
  WALL=$w; H0SEL=$at
  case "$COV" in OK*) H0Q=1; break;; esac
done
[ -n "$WALL" ] || die "no H0 attempt acquired (see ERROR lines)"
for x in csv cfev sum; do cp -p "$OUT/f1-h0-$H0SEL.$x" "$OUT/f1-h0a.$x" || die "cannot copy H0 attempt $H0SEL"; done
case "$WALL" in *:100) WTAG="wall $WALL";; *) WTAG="wall $WALL (Speed% != 100)";; esac
[ $H0Q -eq 1 ] || WTAG="$WTAG; NO qualifying >=1.5 s run in the ladder"
export F1_WALL="$WALL" HERE RIG OUT
f1sum h0a still "$OUT/f1-h0a.csv" --pinned "$PINNED" --qualify 1.5 --export-run "$OUT/f1-h0a-run.csv"
result H0a "$V" "attempt $H0SEL of $at (f1-h0-$H0SEL.*); $WTAG; $D"
if wallrun h0b 1; then f1sum h0b still "$OUT/f1-h0b.csv" --pinned "$PINNED" --qualify 1.5; result H0b "$V" "$RUNINFO; $D"
else herr H0b "$TERR"; fi
BODY=$("$HERE/lua.sh" 'local ok,g=pcall(function() local n=Game.GetPlayer():GetResolvedGenderName(); return n.value or Game.NameToString(n) end); if not ok then return "unknown" end; return g=="Male" and "male" or (g=="Female" and "female" or "unknown")')
BODY=${BODY#OK }; case "$BODY" in male|female) ;; *) BODY=unknown;; esac
if [ "$BODY" = unknown ]; then
  result H0-fp SKIP "body gender unreadable: fingerprint rig not chosen (prof2's knee lengths fell back to female)"
elif [ -s "$OUT/f1-h0a-run.csv" ] && [ -f "$TOOLS/fk.py" ]; then
  python3 -I "$HERE/fingerprint.py" "$OUT/f1-h0a-run.csv" "$BODY" --tools "$TOOLS" > "$OUT/f1-h0a.fingerprint" 2>&1; fprc=$?
  fw=$(sed -n 's/^foot winner \([A-Za-z0-9_]*\) .*/\1/p' "$OUT/f1-h0a.fingerprint")
  case "$fw" in
    fpp_*) fam="ground gait (Ground state)";;
    jump_loop_*|fall_loop) fam="fall loop (Jump/fall)";;
    jump_*|fall_jog) fam="jump entry (Jump, pre-fall)";;
    thrusters_*) fam="thrusters";;
    "") fam="no winner (see f1-h0a.fingerprint)";;
    *) fam="other";;
  esac
  if [ $fprc -ne 0 ]; then herr H0-fp "fingerprint.py exit $fprc (f1-h0a.fingerprint)"
  else result H0-fp INFO "$BODY: foot winner ${fw:-none} -> $fam; $(grep '^foot winner' "$OUT/f1-h0a.fingerprint" | cut -c1-120)"; fi
else
  result H0-fp SKIP "no running frames exported or no $TOOLS/fk.py"
fi

# ---- E1a / E1b: AirThrusters (hooks from the f2b agent, preflighted above) ----
for e in e1a e1b; do
  case "$HOOKS_OK" in
    none) result "$e" SKIP "f2b artifacts not found ($F2B)"; continue;;
    missing) herr "$e" "f2b artifacts present but no hook $HOOKS/$e.sh"; continue;;
  esac
  echo "== $e: hook $HOOKS/$e.sh"
  rm -f "$OUT/f1-$e.csv"
  sh "$HOOKS/$e.sh" "$OUT/f1-$e.csv"; hrc=$?
  checkclear "$e" ""
  if [ $hrc -ne 0 ]; then herr "$e" "hook exited $hrc"; continue; fi
  [ -s "$OUT/f1-$e.csv" ] || { herr "$e" "hook exited 0 but wrote no $OUT/f1-$e.csv"; continue; }
  if [ "$e" = e1a ]; then f1sum "$e" sprint "$OUT/f1-$e.csv"; else f1sum "$e" still "$OUT/f1-$e.csv" --pinned "$PINNED" --qualify 1.5; fi
  result "$e" "$V" "$D"
done

# ---- E2a: readback (diagnostic) ----
if r=$("$HERE/lua.sh" "$(cat "$HERE/e2a.lua")"); then printf '%s\n' "$r" > "$OUT/f1-e2a.txt"; result E2a INFO "$(printf '%s' "$r" | cut -c1-200) (full: f1-e2a.txt)"
else printf '%s\n' "$r" > "$OUT/f1-e2a.txt"; herr E2a "$(printf '%s' "$r" | cut -c1-200)"; fi

# ---- E2b: standing speed probe ----
[ $PROBE -eq 1 ] && mustdisarm "before E2b control"
place 6 0.9 -12 || die "placement for E2b failed"
speed 100 || die "cannot set Speed % 100"
sleep 1.0
CTL=""
if loadprof && stand e2b-ctl 3; then
  f1sum e2b-ctl moving "$OUT/f1-e2b-ctl.csv" --skip 0.5; CTL=$V
  result E2b-ctl "$V" "control, no writer (expect FAIL = idle <= 0.02; anything else invalidates the writer rows); $D"
else herr E2b-ctl "acquisition: $PG"; fi
gate() { # GATE: writer rows are only interpretable when the control is a clean FAIL
  case "$CTL" in FAIL) echo "";; *) echo " [control $CTL: NOT interpretable]";; esac
}
for d in 0 0.001 0.02; do
  st=e2b-cet-$d
  rm -f "$OUT/f1-$st.csv"
  loadprof || { herr "$st" "prof2.lua did not load"; continue; }
  r=$("$HERE/lua.sh" "E2B_DELAY=$d; E2B_INAIR=nil; E2B_VZ=nil; E2B_SECS=4; $(cat "$HERE/e2b-cet.lua")") \
    || { herr "$st" "$r"; "$HERE/lua.sh" 'CF_TICK=nil; PF2_HOOK=nil' >/dev/null; continue; }
  stand "$st" 3; g=$?
  n=$("$HERE/lua.sh" 'PF2_HOOK=nil; return tostring(E2B_N).." skip="..tostring(E2B_SKIP)') || { herr "$st" "hook stop failed: $n"; continue; }
  n=${n#OK }
  [ $g -eq 0 ] || { herr "$st" "acquisition: $PG; writes=$n"; continue; }
  f1sum "$st" moving "$OUT/f1-$st.csv" --skip 0.5 --writes "${n%% *}"; result "$st" "$V" "CET ApplyFeature delay=$d writes=$n$(gate); $D"
done
if [ $PROBE -eq 1 ]; then
  for n in 1 2 3 4; do
    st=e2b-rs$n
    rm -f "$OUT/f1-$st.csv"
    loadprof || { herr "$st" "prof2.lua did not load"; mustdisarm "$st"; continue; }
    r=$("$HERE/lua.sh" "E2B_SECS=5; $(cat "$HERE/e2b-$n.lua")") || { herr "$st" "arm: $r"; mustdisarm "$st"; continue; }
    stand "$st" 3; g=$?
    rb=$("$HERE/lua.sh" 'return Game.CfLocoWriterState(Game.GetPlayer())'); rb=${rb#OK }
    mustdisarm "$st"
    [ $g -eq 0 ] || { herr "$st" "acquisition: $PG; probe $rb"; continue; }
    wn=$(printf '%s' "$rb" | sed -n 's/.* writes=\([0-9]*\),\([0-9]*\),\([0-9]*\),\([0-9]*\),\([0-9]*\).*/\1 \2 \3 \4 \5/p' | cut -d' ' -f"$n")
    f1sum "$st" moving "$OUT/f1-$st.csv" --skip 0.5 --writes "${wn:-none}"
    result "$st" "$V" "redscript writer $n; writes=${wn:-?}; probe $rb$(gate); $D"
  done
  # writer 5 writes only in Running() wallrun air frames: armed after placement/speed, right before the input
  for v in 5 5f; do
    st=e2b-rs$v; fall=false; [ "$v" = 5f ] && fall=true
    if [ $H0Q -ne 1 ]; then result "E2b-rs$v" "NO COVERAGE" "no qualifying H0 wall: skipped"; continue; fi
    arm="TweakDB:SetFlat('Cyberfall.locoSetVz', true); if TweakDB:GetFlat('Cyberfall.locoSetVz') ~= true then error('locoSetVz not set') end; E2B_SECS=12; E2B_FALL=$fall; $(cat "$HERE/e2b-5.lua")"
    if wallrun "$st" 1 "$WALL" "$arm"; then
      rb=$("$HERE/lua.sh" 'return Game.CfLocoWriterState(Game.GetPlayer())'); rb=${rb#OK }
      mustdisarm "$st"
      wn=$(printf '%s' "$rb" | sed -n 's/.* writes=[0-9]*,[0-9]*,[0-9]*,[0-9]*,\([0-9]*\).*/\1/p')
      f1sum "$st" still "$OUT/f1-$st.csv" --pinned "$PINNED" --qualify 1.5
      inv=""; [ "${wn:-0}" -gt 0 ] || inv=" [0 writes: INVALID, not a loss]"
      lab="exploratory composite write (speed + vz -3"; [ "$v" = 5f ] && lab="$lab + fall=1, name UNVERIFIED"; lab="$lab), not full E2c"
      result "E2b-rs$v" "$V" "$lab; $WTAG; $RUNINFO; writes=${wn:-?}$inv; probe $rb; $D"
    else
      mustdisarm "$st"; herr "E2b-rs$v" "$TERR"
    fi
  done
else
  result E2b-rs SKIP "build without LocoProbe.reds or harness yaml without Cyberfall.locoWriter"
fi

# ---- gait recovery after the writer steps: a ground sprint must show a normal stride ----
[ $PROBE -eq 1 ] && mustdisarm "before gait check"
if place 6 2.5 -12 && speed 100 && loadprof; then
  KEYS_DOWN=1
  if keys 'd W' 's 300' 'd LSHIFT' 's 1800' 'u LSHIFT' 'u W' 's 300'; then
    KEYS_DOWN=0
    rm -f "$OUT/f1-gait.csv"
    if getprof "$OUT/f1-gait.csv"; then f1sum gait gait "$OUT/f1-gait.csv" --skip 0.3; result gait "$V" "legs back to normal gait after the writers (FAIL = held pose: reload a checkpoint); $D"
    else herr gait "acquisition: $PG"; fi
  else herr gait "key input failed"; fi
else herr gait "placement/speed/profiler setup failed"; fi

# ---- E3a: sickLocomotion mid-stride, sham first (mark only), then the real switch ----
e3trial() { # e3trial STEP SHAM(true|false) -> f1-STEP.csv; returns 1 with TERR on error
  st=$1; TERR=""
  rm -f "$OUT/f1-$st.csv"
  place 6 2.5 -12 || { TERR="placement failed"; return 1; }
  speed 100 || { TERR="cannot set Speed % 100"; return 1; }
  loadprof || { TERR="prof2.lua did not load"; return 1; }
  keys "t $WALK 60" || { TERR="walk toggle failed"; return 1; }
  WALK_TOGGLED=1; KEYS_DOWN=1
  keys 'd W' 's 2400' || { TERR="key input failed"; return 1; }
  r=$("$HERE/lua.sh" "E3A_VALUE=1.0; E3A_SHAM=$2; $(cat "$HERE/e3a.lua")") || { TERR="e3a.lua: $r"; return 1; }
  keys 's 1600' 'u W' 's 200' || { TERR="key input failed"; return 1; }
  KEYS_DOWN=0
  keys "t $WALK 60" || { TERR="walk toggle off failed"; return 1; }
  WALK_TOGGLED=0
  "$HERE/lua.sh" "E3A_VALUE=0.0; E3A_SHAM=nil; $(cat "$HERE/e3a.lua")" >/dev/null || { TERR="sickLocomotion off failed"; return 1; }
  getprof "$OUT/f1-$st.csv" || { TERR="acquisition: $PG"; return 1; }
  return 0
}
if e3trial e3a-sham true; then
  f1sum e3a-sham switch "$OUT/f1-e3a-sham.csv"; result E3a-sham "$V" "sham (mark only, no event; FAIL/EXPLORATORY expected); $D"
  if e3trial e3a false; then f1sum e3a switch "$OUT/f1-e3a.csv" --sham "$OUT/f1-e3a-sham.csv"; result E3a "$V" "walk key $WALK; vs sham; $D"
  else herr E3a "$TERR"; fi
else
  herr E3a-sham "$TERR"; result E3a "NO COVERAGE" "sham trial failed: no comparison"
fi

# ---- clip-test modes ----
if [ "${F1_CLIP:-1}" = 1 ]; then
  echo "== clip-test.sh ${F1_CLIP_MODES:-(default modes)}"
  CF_CLIP_OUT="$OUT/clip" "$HERE/clip-test.sh" ${F1_CLIP_MODES:-} > "$OUT/f1-clip.log" 2>&1; crc=$?
  tail -n 12 "$OUT/f1-clip.log"
  case $crc in 0) cv=PASS;; 1) cv=FAIL;; 3) cv=SHORT;; 4) cv=LEAK; LEAK=1;; *) cv=ERROR; HERR=1;; esac
  # clip-test only reports LEAK (4) when its verdict was 0: look for its WARNING lines independently
  grep -q 'WARNING wrapper/hold not clear\|WARNING pose_leak' "$OUT/f1-clip.log" && { LEAK=1; [ "$cv" = LEAK ] || cv="$cv+LEAK"; }
  result clip "$cv" "clip-test.sh exit $crc (its own geometry and current Speed %, not the ladder's; log f1-clip.log, profiles in clip/)"
  "$HERE/setpose.sh" Off >/dev/null || { HERR=1; echo "   setpose Off after clip-test failed" >&2; }
else
  result clip SKIP "F1_CLIP=0"
fi

echo
echo "== f1 results ($OUT)"
printf '%-12s| %-12s| %s\n' step verdict detail
cat "$RES"
[ $HERR -ne 0 ] && { echo "run-f1: harness ERROR in at least one trial (see the table): exit 2"; exit 2; }
[ $LEAK -ne 0 ] && { echo "run-f1: a run left a wrapper/hold or logged pose_leak (see WARNING lines)"; exit 4; }
exit 0
