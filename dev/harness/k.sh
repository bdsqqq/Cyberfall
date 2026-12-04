#!/bin/sh
# k.sh "cmd" "cmd" ...  -> sends vkbd commands to z2e and WAITS until they have played out (sums the s/t/m durations)
for c in "$@"; do printf '%s\n' "$c"; done | ssh -o BatchMode=yes bdsqqq@lgo-z2e 'cat > /tmp/h/cmd.fifo'
ms=0
for c in "$@"; do
  set -- $c
  case "$1" in
    s) ms=$((ms + $2));;
    t) ms=$((ms + ${3:-60} + 5));;
    m) a=${2#-}; b=${3#-}; [ "$b" -gt "$a" ] && a=$b; ms=$((ms + (a/8+1)*5));;
  esac
done
python3 -c "import time; time.sleep($ms/1000.0 + 0.15)"
