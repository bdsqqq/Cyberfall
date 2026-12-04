#!/bin/sh
./lua.sh 'local f=Game.GetCameraSystem():GetActiveCameraForward(); return string.format("pitch %.1f deg", math.deg(math.asin(f.z)))'
