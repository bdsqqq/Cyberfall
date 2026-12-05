#!/bin/sh
# place.sh THETA DIST S0 -> teleport onto the test wall and print where V is and which way it faces (no input sent)
THETA=${1:-20}; DIST=${2:-0.9}; S0=${3:-0}
python3 - "$THETA" "$DIST" "$S0" > /tmp/cf-harness/wall.lua <<'PY'
import sys, math
th, d, s0 = map(float, sys.argv[1:4])
n = (-0.83, 0.56); t = (0.56, 0.83); o = (-1115.3, 435.1)
import os
off = float(os.environ.get('CF_WALL_OFF', '0'))  # 3.64 = CyberfallTestLane (dev/lane): its run face is 3.64 m in front of the container face
x = o[0] + t[0]*s0 + n[0]*(d-0.64+off); y = o[1] + t[1]*s0 + n[1]*(d-0.64+off)
r = math.radians(th)
hx = t[0]*math.cos(r) - n[0]*math.sin(r); hy = t[1]*math.cos(r) - n[1]*math.sin(r)
yaw = -math.degrees(math.atan2(hx, hy))
print(f'Game.GetTeleportationFacility():Teleport(Game.GetPlayer(), Vector4.new({x:.3f},{y:.3f},4.6,1), EulerAngles.new(0,0,{yaw:.3f})); return "sent"')
print(f'-- want fwd {hx:.2f} {hy:.2f} at {x:.1f} {y:.1f}', file=sys.stderr)
PY
/tmp/cf-harness/lua.sh "$(cat /tmp/cf-harness/wall.lua)" >/dev/null
sleep 1.8
/tmp/cf-harness/lua.sh 'local p=Game.GetPlayer(); local v=p:GetWorldPosition(); local f=p:GetWorldForward(); return string.format("at %.1f %.1f %.2f fwd %.2f %.2f", v.x, v.y, v.z, f.x, f.y)'
