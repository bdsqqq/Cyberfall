#!/bin/sh
# launch.sh -> start the game and wait until the harness answers (about 80 s). Prints the time it came up.
ssh -o BatchMode=yes bdsqqq@lgo-z2e '. /tmp/h/env.sh; ps -eo args | grep -q "[C]yberpunk2077.exe" && exit 0; nohup steam steam://rungameid/1091500 >/tmp/h/steam-launch.log 2>&1 &'
for i in $(seq 1 40); do
  sleep 5
  r=$(/tmp/cf-harness/lua.sh 'local p=Game.GetPlayer(); if not p then return "noplayer" end; return "ready"' 2>/dev/null)
  case "$r" in *ready*) echo "up $(date +%T)"; exit 0;; esac
done
echo "launch timeout"
