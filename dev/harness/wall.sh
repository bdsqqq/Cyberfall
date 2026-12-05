#!/bin/sh
# wall.sh THETA DIST [S0] [SPRINT_MS] [HOLD_MS] -> one wallrun attempt on the test wall (container wall near spawn).
#   THETA  degrees the heading is turned into the wall (0 = parallel)   DIST  centre-to-wall metres at the start
#   S0     metres back along the wall from the origin point (runway)   SPRINT_MS  sprint before the jump
# Wall frame (measured by raycast): n=(-0.83,0.56) points away from the wall, run direction t=(0.56,0.83), origin o=(-1115.3,435.1,4.5)
THETA=${1:-20}; DIST=${2:-0.55}; S0=${3:-0}; SPR=${4:-900}; HOLD=${5:-1800}
python3 - "$THETA" "$DIST" "$S0" > /tmp/cf-harness/wall.lua <<'PY'
import sys, math
th, d, s0 = map(float, sys.argv[1:4])
n = (-0.83, 0.56); t = (0.56, 0.83); o = (-1115.3, 435.1)
import os
off = float(os.environ.get('CF_WALL_OFF', '0'))  # 3.64 = CyberfallTestLane (dev/lane): its run face is 3.64 m in front of the container face
x = o[0] + t[0]*s0 + n[0]*(d-0.64+off); y = o[1] + t[1]*s0 + n[1]*(d-0.64+off)
# heading = t rotated toward -n by th degrees
r = math.radians(th)
hx = t[0]*math.cos(r) - n[0]*math.sin(r); hy = t[1]*math.cos(r) - n[1]*math.sin(r)
yaw = -math.degrees(math.atan2(hx, hy))
print(f'Game.GetTeleportationFacility():Teleport(Game.GetPlayer(), Vector4.new({x:.3f},{y:.3f},4.6,1), EulerAngles.new(0,0,{yaw:.3f})); return "at {x:.1f},{y:.1f} yaw {yaw:.1f}"')
PY
/tmp/cf-harness/lua.sh "$(cat /tmp/cf-harness/wall.lua)" >/dev/null
sleep 1.8
/tmp/cf-harness/drain.sh >/dev/null
/tmp/cf-harness/k.sh "d W" "s 250" "d LSHIFT" "s $SPR" "t SPACE 90" "s $HOLD" "u W" "u LSHIFT"
sleep 2.5
/tmp/cf-harness/drain.sh
