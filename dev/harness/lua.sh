#!/bin/sh
# lua.sh 'lua code'  -> runs it in the game via the cfharness mod and prints the reply ("OK result" or "ERR message").
# Exit status: 0 on OK, 1 on ERR (the game ran or parsed it and failed), 2 on TIMEOUT (no reply in 15 s) or no ssh.
id=$(date +%s%N)
C='/home/bdsqqq/.local/share/Steam/steamapps/common/Cyberpunk 2077/bin/x64/plugins/cyber_engine_tweaks/mods/cfharness'
printf -- '-- id: %s\n%s\n' "$id" "$1" | ssh -o BatchMode=yes bdsqqq@lgo-z2e "cat > '$C/cmd.lua'" || { echo "TIMEOUT (ssh failed)"; exit 2; }
for i in $(seq 1 30); do
  sleep 0.5
  r=$(ssh -o BatchMode=yes bdsqqq@lgo-z2e "cat '$C/out.txt'" 2>/dev/null)
  case "$r" in
    "$id	OK"*) printf '%s\n' "$r" | cut -f2-; exit 0;;
    "$id"*) printf '%s\n' "$r" | cut -f2-; exit 1;;
  esac
done
echo "TIMEOUT"
exit 2
