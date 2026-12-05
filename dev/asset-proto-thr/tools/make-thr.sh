#!/bin/sh
# offline build of the AirThrusters-trap sets: vanilla json -> edited json -> cr2w -> .archive -> unpack + re-read check.
# usage: make-thr.sh <scratch_dir> <dest_dir> [ease_s]   (dest gets archive/pc/mod/CyberfallThrusterLegs.archive)
# ease_s (default 0): blend window at the start of thrusters_start; 0 = hard hold from frame 0.
set -eu
S="$1"; D="$2"; EASE="${3:-0}"; HERE="$(cd "$(dirname "$0")" && pwd)"
export CYBERFALL_WK="${CYBERFALL_WK:-/tmp/cyberfall-pose-v2-k7Qx2m/tools}"
W=/tmp/cyberfall-pose-v2-k7Qx2m/tools-offline/wk.sh
SRC="${CF_ANIM_JSON:-/tmp/cyberfall-anim-data/json}"
N=CyberfallThrusterLegs
run=$(date +%s); B="$S/thr-$run"; mkdir -p "$B/json" "$B/cr2w" "$B/pack/$N/cyberfall/animations" "$B/out" "$B/reread"
python3 -I "$HERE/build.py" "$SRC" "$B/json" thr "$EASE"
"$W" convert d "$B/json" -o "$B/cr2w" -r '.*\.anims\.json$'
cp "$B"/cr2w/*.anims "$B/pack/$N/cyberfall/animations/"
"$W" pack "$B/pack/$N" -o "$B/out"
"$W" archive "$B/out/$N.archive" -l
"$W" extract "$B/out/$N.archive" -o "$B/reread" -r '.*'
"$W" convert s "$B/reread" -r '.*\.anims$'
python3 -I "$HERE/reread_check.py" "$B/json" "$B/reread/cyberfall/animations" cf_thr_ma cf_thr_wa
mkdir -p "$D/archive/pc/mod"
cp "$B/out/$N.archive" "$D/archive/pc/mod/"
echo "build dir $B"
