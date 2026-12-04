#!/bin/sh
# k.sh "cmd" "cmd" ...  -> sends vkbd commands to z2e (one per argument)
for c in "$@"; do printf '%s\n' "$c"; done | ssh -o BatchMode=yes bdsqqq@lgo-z2e 'cat > /tmp/h/cmd.fifo'
