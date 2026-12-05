#!/bin/sh
# clip-ground.sh [WRAPPER] -> ground positive control for the asset route (dev/asset-proto/README.md step 2). With the wrapper
#   off, then on (WRAPPER: cyberfall_wallrun (default) or cyberfall_wallrun_legs), set from Lua with no Cyberfall run involved:
#   move on flat ground looking down 70 deg, profile every frame (prof-ground.lua) and record. Gaits: jog (W, the keyboard
#   default) and sprint (W + LSHIFT); walk only if CF_WALK_KEY names the rig's walk-toggle key (none by default).
#   Writes ground-<off|on>-<gait>.csv/.mp4 and prints prof-sum.py over them (off as BASE; on judged as Clip, or ClipLegs for
#   the legs wrapper). prof-sum measures from the start of actual motion (hips speed), so --skip counts from input, not from
#   the profiler start. Place V on open flat ground first (not at the wall: place.sh puts V next to it).
# Fail-safe: both wrappers are cleared (checked) at entry and on EXIT/INT/TERM, and the pose setting is restored, so an
#   interrupted run cannot leave cyberfall_wallrun* at 1.0. If the exit message says the clear was not confirmed, run
#   wrapper-off.sh. Scripts: as clip-test.sh (helpers from this dir, k.sh/look.sh/vrec.sh from $CF_RIG, default /tmp/cf-harness).
HERE=$(cd "$(dirname "$0")" && pwd)
RIG=${CF_RIG:-/tmp/cf-harness}
W=${1:-cyberfall_wallrun}
die() { echo "clip-ground: $*" >&2; exit 2; }
case "$W" in cyberfall_wallrun) ON_MODE=Clip;; cyberfall_wallrun_legs) ON_MODE=ClipLegs;; *) die "unknown wrapper '$W'";; esac
case "$CF_WALK_KEY" in *[!A-Za-z0-9_]*) die "bad CF_WALK_KEY '$CF_WALK_KEY'";; esac
for f in lua.sh prof-get.sh setpose.sh wrapper-off.sh; do [ -x "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in prof-ground.lua prof-sum.py; do [ -f "$HERE/$f" ] || die "missing $HERE/$f"; done
for f in k.sh look.sh vrec.sh lua.sh; do [ -x "$RIG/$f" ] || die "missing rig script $RIG/$f (run dev/harness/stage.sh)"; done
command -v python3 >/dev/null || die "python3 not found"
cd "$RIG" || die "no rig dir $RIG"
r=$("$HERE/lua.sh" 'if not Game.GetPlayer() then error("no player") end; return Game.CfWallrunWrapperState(Game.GetPlayer())') \
  || die "game/harness not ready or build without CfWallrunWrapperState: $r"
echo "preflight ok: $r"
OUT=${CF_CLIP_OUT:-$RIG/ground-$(date +%m%d-%H%M)}
mkdir -p "$OUT" || die "cannot create $OUT"
PREV=$("$HERE/setpose.sh" --get) || PREV=Glide
REC=""
cleanup() {
  [ -n "$REC" ] && "$RIG/vrec.sh" stop "$REC" >/dev/null 2>&1
  "$RIG/k.sh" 'u W' 'u S' 'u LSHIFT' >/dev/null 2>&1
  "$HERE/lua.sh" 'CF_TICK=nil; return "profiler off"' >/dev/null 2>&1
  "$HERE/wrapper-off.sh" || echo "clip-ground: WARNING wrapper clear NOT confirmed: run wrapper-off.sh by hand" >&2
  "$HERE/setpose.sh" "$PREV" >/dev/null || echo "clip-ground: WARNING could not restore pose $PREV" >&2
  "$RIG/look.sh" 0 >/dev/null 2>&1
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
"$HERE/wrapper-off.sh" >/dev/null || die "could not clear the wrappers at entry"
# SET VALUE: queue W=VALUE through the mod (so the readback tracks it) and check the game said OK and the readback agrees.
SET() {
  r=$("$HERE/lua.sh" "local p=Game.GetPlayer(); Game.CfWallrunWrapperSet(p, CName.new('$W'), $1); return Game.CfWallrunWrapperState(p)") \
    || die "setting $W=$1 failed: $r"
  case "$r" in *"$([ "$W" = cyberfall_wallrun ] && echo wallrun || echo legs)=$1"*) ;; *) die "readback disagrees after $W=$1: $r";; esac
}
GAITS="jog sprint"; [ -n "$CF_WALK_KEY" ] && GAITS="walk $GAITS"
"$HERE/setpose.sh" Off >/dev/null || die "setpose Off failed"
"$RIG/look.sh" -70 >/dev/null
for state in off on; do
  if [ $state = on ]; then SET 1.000; else "$HERE/wrapper-off.sh" >/dev/null || die "wrapper clear failed"; fi
  sleep 0.5
  for g in $GAITS; do
    case $g in
      walk) DOWN="t $CF_WALK_KEY 60"; HOLD="d W"; UP="u W"; AFTER="t $CF_WALK_KEY 60";;
      jog) DOWN="s 1"; HOLD="d W"; UP="u W"; AFTER="s 1";;
      sprint) DOWN="d LSHIFT"; HOLD="d W"; UP="u W"; AFTER="u LSHIFT";;
    esac
    REC="ground-$state-$g"; "$RIG/vrec.sh" start "$REC"
    "$HERE/lua.sh" "$(cat "$HERE/prof-ground.lua")" >/dev/null || die "prof-ground.lua did not load"
    "$RIG/k.sh" "$DOWN" "$HOLD" 's 2400' "$UP" "$AFTER"
    echo "   $state $g: $("$HERE/prof-get.sh" "$OUT/ground-$state-$g.csv")"
    "$RIG/vrec.sh" stop "$REC"; mv -f "$RIG/$REC.mp4" "$OUT/" 2>/dev/null; REC=""
    # walk back so the next gait starts from about the same spot
    "$RIG/k.sh" 's 400' 'd S' 's 2400' 'u S' 's 400'
  done
done
echo "== summary ($OUT, wrapper $W)"
set --
for f in "$OUT"/ground-off-*.csv; do [ -f "$f" ] && set -- "$@" --mode Off "$f"; done
for f in "$OUT"/ground-on-*.csv; do [ -f "$f" ] && set -- "$@" --mode "$ON_MODE" "$f"; done
python3 -I "$HERE/prof-sum.py" --skip 0.8 "$@"
exit $?
