#!/bin/sh
# clip-test.sh [MODES...] -> asset-route A/B on the test wall (dev/asset-proto/README.md). For each pose mode (default:
#   Off Glide Clip ClipLegs ClipIK ClipHold): set it, run the profile loop's wallrun at level pitch with prof-run.lua on,
#   save prof-<mode>.csv + prof-<mode>.cfev, then a second identical run at -70 deg pitch recorded to clip-<mode>.mp4
#   (profiled too, as prof-<mode>-p70.csv, plus clip-<mode>.cfev). After each run: the wrapper readback
#   (Game.CfWallrunWrapperState) must show both keys queued at 0 and nothing owned. Ends with prof-sum.py over every csv.
#   Mac side; needs the installed build with the Clip modes and CfWallrunWrapperState, the CyberfallWallrunLegs
#   .archive/.archive.xl in archive/pc/mod, cfharness with Cyberfall.liveLog, and the game at the test wall.
#   Restore the saves afterwards (docs/method.md).
# Scripts: the new helpers (lua.sh cfev.sh prof-get.sh setpose.sh wrapper-off.sh prof-run.lua prof-sum.py) are used from this
#   script's own directory; the rig scripts (k.sh look.sh place.sh vrec.sh) from $CF_RIG (default /tmp/cf-harness), which is
#   also the working directory (look.sh calls ./lua.sh and ./k.sh). dev/harness/stage.sh keeps the rig copies current.
# Events: per run, between "CFMARK start/end <tag>" lines in z2e's cfev-live.log (cfev.sh), never drain.sh.
# Exit: prof-sum.py's status (0 PASS/BASE, 1 FAIL, 3 inconclusive), 4 if any run left a wrapper/hold or logged pose_leak,
#   2 on a preflight or harness failure.
HERE=$(cd "$(dirname "$0")" && pwd)
RIG=${CF_RIG:-/tmp/cf-harness}
NAMES="Cycle Off Fall Step Glide Orient Sink Hide SlidePose Clip ClipLegs ClipIK ClipHold Thruster"
MODES=${*:-Off Glide Clip ClipLegs ClipIK ClipHold}
die() { echo "clip-test: $*" >&2; exit 2; }
for m in $MODES; do case " $NAMES " in *" $m "*) ;; *) die "unknown mode '$m' (known: $NAMES)";; esac; done
# preflight: every dependency before any input is sent
for f in lua.sh cfev.sh prof-get.sh setpose.sh wrapper-off.sh; do [ -x "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in prof-run.lua prof-sum.py; do [ -f "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in k.sh look.sh place.sh vrec.sh lua.sh; do [ -x "$RIG/$f" ] || die "missing rig script $RIG/$f (run dev/harness/stage.sh)"; done
command -v python3 >/dev/null || die "python3 not found"
cd "$RIG" || die "no rig dir $RIG"
r=$("$HERE/lua.sh" 'if not Game.GetPlayer() then error("no player") end; return Game.CfWallrunWrapperState(Game.GetPlayer())') \
  || die "game/harness not ready or build without CfWallrunWrapperState: $r"
echo "preflight ok: $r"
OUT=${CF_CLIP_OUT:-$RIG/clip-$(date +%m%d-%H%M)}
mkdir -p "$OUT" || die "cannot create $OUT"
PREV=$("$HERE/setpose.sh" --get) || PREV=Glide
REC=""
cleanup() {
  [ -n "$REC" ] && "$RIG/vrec.sh" stop "$REC" >/dev/null 2>&1
  "$HERE/lua.sh" 'CF_TICK=nil; return "profiler off"' >/dev/null 2>&1
  "$HERE/setpose.sh" "$PREV" >/dev/null || echo "clip-test: WARNING could not restore pose $PREV" >&2
  "$HERE/wrapper-off.sh" || echo "clip-test: WARNING wrapper clear NOT confirmed: run wrapper-off.sh by hand" >&2
  "$RIG/look.sh" 0 >/dev/null 2>&1
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
"$HERE/wrapper-off.sh" >/dev/null || die "could not clear the wrappers at entry"
LEAK=0
RUNKEYS() { "$RIG/k.sh" 'd W' 's 250' 'd LSHIFT' 's 700' 't SPACE 90' 's 1900' 'u W' 'u LSHIFT' 's 300'; }
# trial TAG CSV CFEV [record]
trial() {
  "$HERE/cfev.sh" mark start "$1" >/dev/null || die "cfev mark start $1 failed"
  "$HERE/lua.sh" "$(cat "$HERE/prof-run.lua")" >/dev/null || die "prof-run.lua did not load"
  if [ -n "$4" ]; then REC="$4"; "$RIG/vrec.sh" start "$4"; fi
  RUNKEYS
  if [ -n "$4" ]; then "$RIG/vrec.sh" stop "$4"; REC=""; mv -f "$RIG/$4.mp4" "$OUT/" 2>/dev/null; fi
  pg=$("$HERE/prof-get.sh" "$2"); pgrc=$?
  sleep 0.5 # landing and run_end are logged by now; the end mark drains whatever the background drain has not appended
  "$HERE/cfev.sh" mark end "$1" >/dev/null || die "cfev mark end $1 failed"
  "$HERE/cfev.sh" slice "$1" > "$3" || die "cfev slice $1 failed"
  rb=$("$HERE/lua.sh" 'return Game.CfWallrunWrapperState(Game.GetPlayer())') || die "readback failed: $rb"
  rb=${rb#OK }
  echo "   $1: $pg, runs=$(grep -c '"ev":"run_start"' "$3") $(grep -o '"dur":[0-9.]*' "$3" | tr '\n' ' ')"
  [ $pgrc -eq 1 ] && echo "   WARNING profiler errors (see first_err above)"
  # thruster fields (builds with ThrusterMode.reds) must be clear too: a dirty one breaks the prefix match below
  case "$rb" in *" thr="*) case "$rb" in *" thr=0.000 thr_owned=false"*) ;; *) rb="THRUSTER NOT CLEAR: $rb";; esac;; esac
  case "$rb" in "wallrun=0.000 legs=0.000 owned=false hold=false zero_pending=false"*) ;;
    *) echo "   WARNING wrapper/hold not clear after the run: $rb"; LEAK=1;; esac
  grep -q '"ev":"pose_leak"' "$3" && { echo "   WARNING pose_leak logged (the Tick backstop cleared something)"; LEAK=1; }
}
TS=$(date +%H%M%S)
for m in $MODES; do
  sp=$("$HERE/setpose.sh" "$m") || die "setpose $m failed"
  echo "== $m: $sp"
  # level-pitch profile run (same keystrokes as the 5 Dec profile loop)
  "$RIG/look.sh" 0 >/dev/null
  "$RIG/place.sh" 6 0.9 -12 >/dev/null
  trial "$TS-$m" "$OUT/prof-$m.csv" "$OUT/prof-$m.cfev"
  # recorded run, camera pitched down 70 deg (look.sh: negative is down)
  "$RIG/place.sh" 6 0.9 -12 >/dev/null
  "$RIG/look.sh" -70 >/dev/null
  trial "$TS-$m-p70" "$OUT/prof-$m-p70.csv" "$OUT/clip-$m.cfev" "clip-$m"
  "$RIG/look.sh" 0 >/dev/null
done
echo "== summary ($OUT)"
python3 -I "$HERE/prof-sum.py" "$OUT"/prof-*.csv
rc=$?
[ $rc -eq 0 ] && [ $LEAK -ne 0 ] && rc=4
exit $rc
