#!/bin/sh
# lua.sh 'lua code'  -> runs it in the game via the cfharness mod, prints the result
id=$(date +%s%N)
C='/home/bdsqqq/.local/share/Steam/steamapps/common/Cyberpunk 2077/bin/x64/plugins/cyber_engine_tweaks/mods/cfharness'
printf -- '-- id: %s\n%s\n' "$id" "$1" | ssh -o BatchMode=yes bdsqqq@lgo-z2e "cat > '$C/cmd.lua'"
for i in $(seq 1 30); do
  sleep 0.5
  r=$(ssh -o BatchMode=yes bdsqqq@lgo-z2e "cat '$C/out.txt'" 2>/dev/null)
  case "$r" in "$id"*) printf '%s\n' "$r" | cut -f2-; exit 0;; esac
done
echo "TIMEOUT"
