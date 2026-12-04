#!/bin/sh
# vrec.sh start NAME | vrec.sh stop NAME  -> record z2e screen to /tmp/cf-harness/NAME.mp4
if [ "$1" = start ]; then ssh -o BatchMode=yes bdsqqq@lgo-z2e ". /tmp/h/env.sh; (nohup wf-recorder -c libx264 -p preset=ultrafast -f /tmp/h/$2.mp4 >/tmp/h/rec.log 2>&1 &); sleep 1"
else ssh -o BatchMode=yes bdsqqq@lgo-z2e "pkill -INT -f '[w]f-recorder'; sleep 2.5"; scp -q bdsqqq@lgo-z2e:/tmp/h/$2.mp4 /tmp/cf-harness/$2.mp4; fi
