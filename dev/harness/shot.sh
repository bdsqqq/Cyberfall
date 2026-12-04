#!/bin/sh
# shot.sh NAME  -> grabs z2e's screen to /tmp/cf-harness/NAME.png (900 px wide)
n=${1:-shot}
ssh -o BatchMode=yes bdsqqq@lgo-z2e ". /tmp/h/env.sh; grim /tmp/h/$n.png" && scp -q bdsqqq@lgo-z2e:/tmp/h/$n.png /tmp/cf-harness/$n.png && sips -Z 900 /tmp/cf-harness/$n.png --out /tmp/cf-harness/$n-s.png >/dev/null && echo /tmp/cf-harness/$n-s.png
