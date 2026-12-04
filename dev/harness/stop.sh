#!/bin/sh
ssh -o BatchMode=yes bdsqqq@lgo-z2e 'pkill -TERM -f "[C]yberpunk2077.exe"; for i in 1 2 3 4 5 6 7 8 9 10; do sleep 2; n=$(ps -eo args | grep -c "[C]yberpunk2077.exe"); [ "$n" = 0 ] && break; done; echo stopped procs=$n'
