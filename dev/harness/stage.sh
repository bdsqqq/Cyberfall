#!/bin/sh
# stage.sh [RIG_DIR] -> copy every dev/harness script, Lua file and Python file into the rig dir (default /tmp/cf-harness,
#   or $CF_RIG). Only files that exist in dev/harness are written, so rig-only files (all.sh, wall.lua, captures...) are never
#   touched; nothing is deleted. Prints each new or updated file. Run before any harness session.
HERE=$(cd "$(dirname "$0")" && pwd)
RIG=${1:-${CF_RIG:-/tmp/cf-harness}}
mkdir -p "$RIG" || exit 1
new=0; upd=0; same=0
for f in "$HERE"/*.sh "$HERE"/*.lua "$HERE"/*.py; do
  [ -f "$f" ] || continue
  b=$(basename "$f")
  if [ ! -e "$RIG/$b" ]; then st=new; new=$((new + 1))
  elif cmp -s "$f" "$RIG/$b"; then same=$((same + 1)); continue
  else st=updated; upd=$((upd + 1)); fi
  cp -p "$f" "$RIG/$b" || { echo "stage.sh: copy failed: $b" >&2; exit 1; }
  case "$b" in *.sh|*.py) chmod +x "$RIG/$b";; esac
  echo "  $st $b"
done
echo "stage.sh: $new new, $upd updated, $same unchanged -> $RIG (cfharness/init.lua is a CET mod: deploy it to z2e separately)"
