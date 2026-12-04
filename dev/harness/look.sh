#!/bin/sh
# look.sh TARGET_PITCH_DEG  -> closed loop on the real camera pitch (the camera lags the mouse by seconds and clamps at +-80)
T=${1:--60}
for i in 1 2 3 4 5 6 7 8; do
  p=$(./lua.sh 'local f=Game.GetCameraSystem():GetActiveCameraForward(); return string.format("%.1f", math.deg(math.asin(f.z)))' | sed 's/^OK //')
  d=$(python3 -c "print(int(($T - $p) * -14))")   # positive mouse dy looks down
  ad=${d#-}; [ "$ad" -lt 25 ] && { echo "pitch $p"; exit 0; }
  ./k.sh "m 0 $d"; sleep 1.6
done
echo "pitch ~$p (gave up)"
