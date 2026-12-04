#!/bin/sh
# rec.sh NAME THETA DIST S0 [PITCH] -> one scripted wallrun with the camera pitched down, recorded to NAME.mp4 (+ NAME.cfev)
cd /tmp/cf-harness
N=$1; TH=${2:-20}; D=${3:-1.0}; S0=${4:--12}; PITCH=${5:--68}
./place.sh "$TH" "$D" "$S0" >/dev/null; ./look.sh "$PITCH" >/dev/null; ./drain.sh >/dev/null
ssh -o BatchMode=yes bdsqqq@lgo-z2e ". /tmp/h/env.sh; (nohup wf-recorder -c libx264 -p preset=ultrafast -f /tmp/h/$N.mp4 >/tmp/h/rec.log 2>&1 &); sleep 1"
./k.sh "d W" "s 250" "d LSHIFT" "s 700" "t SPACE 90" "s 1900" "u W" "u LSHIFT" "s 500"
ssh -o BatchMode=yes bdsqqq@lgo-z2e "pkill -INT -f '[w]f-recorder'; sleep 2.5"
scp -q bdsqqq@lgo-z2e:/tmp/h/$N.mp4 $N.mp4
./drain.sh > $N.cfev
./look.sh 0 >/dev/null
echo "$N: starts=$(rg -c '"ev":"run_start"' $N.cfev) $(rg -o '"dur":[0-9.]+' $N.cfev | tr '\n' ' ')"
