# test rig (z2e)

Drives the real game with nobody at the machine. DEV ONLY, never part of the mod.

- `vkbd.c` virtual keyboard and mouse (uinput). Run `./vkbd < cmd.fifo`; `k.sh "d W" "s 500" "u W"` feeds it.
- `cfharness/` CET mod: runs `cmd.lua` when its `-- id:` line changes (`lua.sh 'code'`) and exposes
  `CyberfallSystem:DrainLines()` (`drain.sh`) so CFEV lines can be read while the game runs. Needs
  `cyberfall-harness.yaml` (`Cyberfall.liveLog: true`) in `r6/tweaks/Cyberfall/`.
- `shot.sh NAME` screenshot via grim; `wf-recorder` records video on z2e.
- `place.sh THETA DIST S0` teleports V next to the test wall (container wall near the spawn, wall frame measured by
  raycast); `wall.sh THETA DIST S0 SPRINT_MS HOLD_MS` then sprints, jumps and prints the CFEV lines.
- `setpose.sh NAME` sets the pose mode. `prof-run.lua` (wallrun frames) / `prof-ground.lua` (every frame) profile hips and feet;
  `prof-sum.py` (python3 -I) tabulates them. `clip-test.sh` / `clip-ground.sh` run the asset-route A/B (dev/asset-proto/README.md).

Launch: `steam steam://rungameid/1091500` with `XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1`.
Stop: `pkill -TERM -f "[C]yberpunk2077.exe"` (bracketed, or it matches the ssh shell).
Back up saves first (`saves-backup-*` checkpoints). Scripts assume `/tmp/cf-harness` on the Mac and `/tmp/h` on z2e.
