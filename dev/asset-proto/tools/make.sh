#!/bin/sh
# end-to-end offline build: vanilla json -> edited json -> cr2w -> .archive -> unpack + re-read check.
# usage: make.sh <scratch_dir> <dest_dir>   (dest gets archive/pc/mod/CyberfallWallrunLegs.archive)
# env: CYBERFALL_WK (wk.sh tool root), CYBERFALL_WK_SH (wk.sh path), CYBERFALL_ANIM_DATA (json at $CYBERFALL_ANIM_DATA/json) or CF_ANIM_JSON.
set -eu
S="$1"; D="$2"; HERE="$(cd "$(dirname "$0")" && pwd)"
export CYBERFALL_WK="${CYBERFALL_WK:-/tmp/cyberfall-pose-v2-k7Qx2m/tools}"
W="${CYBERFALL_WK_SH:-/tmp/cyberfall-pose-v2-k7Qx2m/tools-offline/wk.sh}"
AD="${CYBERFALL_ANIM_DATA:-/tmp/cyberfall-anim-data}"
SRC="${CF_ANIM_JSON:-$AD/json}"
run=$(date +%s); B="$S/run-$run"; mkdir -p "$B/json" "$B/cr2w" "$B/pack/CyberfallWallrunLegs/cyberfall/animations" "$B/out" "$B/reread"
python3 -I "$HERE/build.py" "$SRC" "$B/json"
"$W" convert d "$B/json" -o "$B/cr2w" -r '.*\.anims\.json$'
cp "$B"/cr2w/*.anims "$B/pack/CyberfallWallrunLegs/cyberfall/animations/"
"$W" pack "$B/pack/CyberfallWallrunLegs" -o "$B/out"
"$W" archive "$B/out/CyberfallWallrunLegs.archive" -l
"$W" extract "$B/out/CyberfallWallrunLegs.archive" -o "$B/reread" -r '.*'
"$W" convert s "$B/reread" -r '.*\.anims$'
python3 -I "$HERE/reread_check.py" "$B/json" "$B/reread/cyberfall/animations"
mkdir -p "$D/archive/pc/mod"
cp "$B/out/CyberfallWallrunLegs.archive" "$D/archive/pc/mod/"
echo "build dir $B"
