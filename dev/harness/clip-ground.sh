#!/bin/sh
# clip-ground.sh [WRAPPER] -> ground positive control for the asset route (dev/asset-proto/README.md step 2). With the wrapper
#   off, then on (WRAPPER: cyberfall_wallrun (default) or cyberfall_wallrun_legs), set from Lua with no Cyberfall run involved:
#   move on flat ground looking down 70 deg, profile every frame (prof-ground.lua) and record. Gaits: jog (W, the keyboard
#   default) and sprint (W + LSHIFT); walk only if CF_WALK_KEY names the rig's walk-toggle key (none by default).
#   Writes ground-<off|on>-<gait>.csv/.mp4 and prints prof-sum.py over them. Pass for "on": hips p2p and foot ranges far below "off".
#   Place V on open flat ground first (not at the wall: place.sh puts V next to it).
cd /tmp/cf-harness
W=${1:-cyberfall_wallrun}
OUT=${CF_CLIP_OUT:-/tmp/cf-harness/ground-$(date +%m%d-%H%M)}
mkdir -p "$OUT"
SET() { ./lua.sh "local e=NewObject('AnimWrapperWeightSetter'); e.key=CName.new('$W'); e.value=$1; Game.GetPlayer():QueueEvent(e); return '$W=$1'"; }
GAITS="jog sprint"; [ -n "$CF_WALK_KEY" ] && GAITS="walk $GAITS"
./setpose.sh Off >/dev/null
./look.sh -70 >/dev/null
for state in off on; do
  if [ $state = on ]; then SET 1.0; else SET 0.0; ./lua.sh 'Game.CfWallrunLegsWrapper(Game.GetPlayer(), false); return "cleared"' >/dev/null; fi
  sleep 0.5
  for g in $GAITS; do
    case $g in
      walk) DOWN="t $CF_WALK_KEY 60"; HOLD="d W"; UP="u W"; AFTER="t $CF_WALK_KEY 60";;
      jog) DOWN="s 1"; HOLD="d W"; UP="u W"; AFTER="s 1";;
      sprint) DOWN="d LSHIFT"; HOLD="d W"; UP="u W"; AFTER="u LSHIFT";;
    esac
    ./lua.sh "$(cat prof-ground.lua)" >/dev/null
    ./vrec.sh start "ground-$state-$g"
    # 0.6 s to get up to speed is profiled too: prof-sum.py --skip 0.8 drops it
    ./k.sh "$DOWN" "$HOLD" 's 2400' "$UP" "$AFTER" 's 400'
    ./vrec.sh stop "ground-$state-$g"
    ./lua.sh 'CF_TICK=nil; return table.concat(PF or {}, ";")' | sed 's/^OK //' > "$OUT/ground-$state-$g.csv"
    mv -f "/tmp/cf-harness/ground-$state-$g.mp4" "$OUT/" 2>/dev/null
    # walk back so the next gait starts from about the same spot
    ./k.sh 'd S' 's 2400' 'u S' 's 400'
  done
done
SET 0.0 >/dev/null
./lua.sh 'Game.CfWallrunLegsWrapper(Game.GetPlayer(), false); return "cleared"' >/dev/null
./look.sh 0 >/dev/null
./setpose.sh Glide >/dev/null
echo "== summary ($OUT, wrapper $W)"
python3 -I ./prof-sum.py --skip 0.8 "$OUT"/ground-*.csv
