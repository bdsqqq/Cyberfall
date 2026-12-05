#!/bin/sh
# offline build of the AirThrusters-trap sets: vanilla json -> edited json -> cr2w -> .archive -> unpack + re-read check.
# usage: make-thr.sh <scratch_dir> <dest_dir> [ease_s]   (dest gets archive/pc/mod/CyberfallThrusterLegs.archive)
# env: CYBERFALL_WK (wk.sh tool root), CYBERFALL_WK_SH (wk.sh path), CYBERFALL_ANIM_DATA (json at $CYBERFALL_ANIM_DATA/json) or CF_ANIM_JSON.
# ease_s (default 0): blend window at the start of thrusters_start; 0 = hard hold from frame 0.
set -eu
S="$1"; D="$2"; EASE="${3:-0}"; HERE="$(cd "$(dirname "$0")" && pwd)"
export CYBERFALL_WK="${CYBERFALL_WK:-/tmp/cyberfall-pose-v2-k7Qx2m/tools}"
W="${CYBERFALL_WK_SH:-/tmp/cyberfall-pose-v2-k7Qx2m/tools-offline/wk.sh}"
AD="${CYBERFALL_ANIM_DATA:-/tmp/cyberfall-anim-data}"
SRC="${CF_ANIM_JSON:-$AD/json}"
N=CyberfallThrusterLegs
run=$(date +%s); B="$S/thr-$run"; mkdir -p "$B/json" "$B/cr2w" "$B/pack/$N/cyberfall/animations" "$B/out" "$B/reread"
# build.py/reread_check.py import animbuf, fk (and verify_thr.py bonetable) from their own dir; stage them with the
# shared helpers from dev/asset-proto/tools so the thr copies win.
TL="$B/tools"; mkdir -p "$TL"
cp "$HERE/../../asset-proto/tools/animbuf.py" "$HERE/../../asset-proto/tools/fk.py" "$HERE/../../asset-proto/tools/bonetable.py" "$TL/"
cp "$HERE"/*.py "$TL/"
python3 -I "$TL/build.py" "$SRC" "$B/json" thr "$EASE"
"$W" convert d "$B/json" -o "$B/cr2w" -r '.*\.anims\.json$'
cp "$B"/cr2w/*.anims "$B/pack/$N/cyberfall/animations/"
"$W" pack "$B/pack/$N" -o "$B/out"
"$W" archive "$B/out/$N.archive" -l
"$W" extract "$B/out/$N.archive" -o "$B/reread" -r '.*'
"$W" convert s "$B/reread" -r '.*\.anims$'
python3 -I "$TL/reread_check.py" "$B/json" "$B/reread/cyberfall/animations" cf_thr_ma cf_thr_wa
mkdir -p "$D/archive/pc/mod"
cp "$B/out/$N.archive" "$D/archive/pc/mod/"
echo "build dir $B"
