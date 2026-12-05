#!/bin/sh
# Cyberfall fallback D, offline build: vanilla player_locomotion.animgraph -> patched -> .archive -> unpack + re-read check.
# usage: make.sh <scratch_dir> [raw_graph]
#   raw_graph defaults to the build-26161058 extraction under $CYBERFALL_ANIM_DATA/raw (default /tmp/cyberfall-anim-data).
#   env: CYBERFALL_WK (wk.sh tool root), CYBERFALL_WK_SH (wk.sh path), CYBERFALL_ANIM_DATA.
# output: <scratch>/run-<ts>/out/CyberfallWallrunGraph.archive (contains exactly
#   base\gameplay\anim_graphs\player_locomotion.animgraph). nothing is installed.
set -eu
S="$1"; HERE="$(cd "$(dirname "$0")" && pwd)"
export CYBERFALL_WK="${CYBERFALL_WK:-/tmp/cyberfall-pose-v2-k7Qx2m/tools}"
W="${CYBERFALL_WK_SH:-/tmp/cyberfall-pose-v2-k7Qx2m/tools-offline/wk.sh}"
AD="${CYBERFALL_ANIM_DATA:-/tmp/cyberfall-anim-data}"
RAW="${2:-$AD/raw/basegame_1_engine/base/gameplay/anim_graphs/player_locomotion.animgraph}"
REL=base/gameplay/anim_graphs
NAME=CyberfallWallrunGraph
B="$S/run-$(date +%s)"
mkdir -p "$B/src" "$B/rt-orig" "$B/patched" "$B/pack/$NAME/$REL" "$B/rt-patched" "$B/out" "$B/reread"
cp "$RAW" "$B/src/player_locomotion.animgraph"
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
# 1. control: the unmodified graph must round-trip byte-identically (it does on WolvenKit 9.1.0 / build 26161058).
"$W" convert s "$B/src/player_locomotion.animgraph" -o "$B/src" >/dev/null
"$W" convert d "$B/src/player_locomotion.animgraph.json" -o "$B/rt-orig" >/dev/null
[ "$(sha "$B/src/player_locomotion.animgraph")" = "$(sha "$B/rt-orig/player_locomotion.animgraph")" ] \
  || { echo "unmodified round trip differs: refusing"; exit 1; }
echo "control round trip: byte-identical"
# 2. patch json, 3. json -> cr2w
python3 -I "$HERE/patch_graph.py" "$B/src/player_locomotion.animgraph.json" "$B/patched/player_locomotion.animgraph.json"
"$W" convert d "$B/patched/player_locomotion.animgraph.json" -o "$B/pack/$NAME/$REL" >/dev/null
test -s "$B/pack/$NAME/$REL/player_locomotion.animgraph"
# 4. pack, list, unpack, compare bytes, re-serialize and validate structure
"$W" pack "$B/pack/$NAME" -o "$B/out" >/dev/null
"$W" archive "$B/out/$NAME.archive" -l
"$W" extract "$B/out/$NAME.archive" -o "$B/reread" -r '.*' >/dev/null
[ "$(sha "$B/pack/$NAME/$REL/player_locomotion.animgraph")" = "$(sha "$B/reread/$REL/player_locomotion.animgraph")" ] \
  || { echo "unpacked graph differs from staged"; exit 1; }
[ "$(find "$B/reread" -type f | wc -l | tr -d ' ')" = 1 ] || { echo "archive holds more than one file"; exit 1; }
"$W" convert s "$B/reread/$REL/player_locomotion.animgraph" -o "$B/rt-patched" >/dev/null
# re-read json must deserialize back to the same bytes (stable on a second WolvenKit round trip)
mkdir -p "$B/rt2"
"$W" convert d "$B/rt-patched/player_locomotion.animgraph.json" -o "$B/rt2" >/dev/null
[ "$(sha "$B/rt2/player_locomotion.animgraph")" = "$(sha "$B/reread/$REL/player_locomotion.animgraph")" ] \
  || { echo "patched graph not stable on second round trip"; exit 1; }
echo "patched second round trip: byte-identical"
python3 -I "$HERE/validate.py" "$B/src/player_locomotion.animgraph.json" "$B/rt-patched/player_locomotion.animgraph.json"
echo "vanilla  $(sha "$B/src/player_locomotion.animgraph")  $(wc -c < "$B/src/player_locomotion.animgraph") B"
echo "patched  $(sha "$B/reread/$REL/player_locomotion.animgraph")  $(wc -c < "$B/reread/$REL/player_locomotion.animgraph") B"
echo "archive  $(sha "$B/out/$NAME.archive")  $B/out/$NAME.archive"
D="${CF_GRAPH_DEST:-}"
if [ -n "$D" ]; then mkdir -p "$D/archive/pc/mod"; cp "$B/out/$NAME.archive" "$D/archive/pc/mod/"; echo "copied to $D/archive/pc/mod/$NAME.archive"; fi
echo "BUILD_OK $B"
