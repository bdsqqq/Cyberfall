# test rig (z2e)

Drives the real game with nobody at the machine. DEV ONLY, never part of the mod.

- `vkbd.c` virtual keyboard and mouse (uinput). Run `./vkbd < cmd.fifo`; `k.sh "d W" "s 500" "u W"` feeds it.
- `cfharness/` CET mod: runs `cmd.lua` when its `-- id:` line changes (`lua.sh 'code'`: exit 0 OK, 1 ERR, 2 TIMEOUT) and
  drains `CyberfallSystem:DrainLines()` into `cfev-live.log` (in the mod folder on z2e) every 0.25 s, so CFEV lines can be read
  while the game runs. Needs `cyberfall-harness.yaml` (`Cyberfall.liveLog: true`) in `r6/tweaks/Cyberfall/`. Errors thrown by
  a `CF_TICK` hook are counted in `CF_TICK_ERR` / `CF_TICK_ERR1`, not swallowed.
- Per-run events: `cfev.sh mark start TAG`, the run, `cfev.sh mark end TAG`, then `cfev.sh slice TAG`. Each mark drains and
  writes its marker in one Lua call, so it cannot interleave with the background drain. `drain.sh` only shows what the
  background drain has not taken yet (usually nothing): never use it to collect a trial.
- `shot.sh NAME` screenshot via grim; `wf-recorder` records video on z2e.
- `place.sh THETA DIST S0` teleports V next to the test wall (container wall near the spawn, wall frame measured by
  raycast); `wall.sh THETA DIST S0 SPRINT_MS HOLD_MS` then sprints, jumps and prints the CFEV lines.
- `setpose.sh NAME` sets the pose mode and checks the readback (`--get` prints it). `prof-run.lua` (wallrun frames) /
  `prof-ground.lua` (every frame) profile hips and feet; `prof-get.sh OUT.csv` stops the profiler, saves the frames and prints
  `frames= n_err= miss=` plus the first sampler error. `prof-sum.py` (python3 -I) judges them per mode (see its docstring; exit
  0 pass, 1 FAIL, 3 SHORT/no data, 2 usage). `clip-test.sh` / `clip-ground.sh` run the asset-route A/B (dev/asset-proto/README.md).
- f1 session (`/tmp/cf-research/f1/plan.md`): `prof2.lua` logs every frame (not only `Running()`; `running`/`air`/`mark` flag
  columns, hips relative to the player origin, hip-to-foot distance, knee flexion, foot axis) and `prof2-sum.py` judges it
  (`--judge still|moving|switch|sprint|base`, windows 0.30-0.60 s / >0.60 s after run start plus air-only; same exit codes as
  `prof-sum.py`). `e2a.lua`, `e2b-N.lua` (redscript writer N via the dev flat `Cyberfall.locoWriter`, `LocoProbe.reds`),
  `e2b-cet.lua` and `e3a.lua` are the single experiments; `run-f1.sh` runs them all in order with a results table and a
  cleanup trap (wrappers, `locoWriter` 0, pose, Speed %). E1a/E1b call hooks under `$F1_HOOKS` and skip without them.
- `wrapper-off.sh` clears both asset-route wrappers unconditionally and prints the readback. The readback
  (`Game.CfWallrunWrapperState(Game.GetPlayer())`) is the last value Cyberfall *queued* per key plus CfPose's flags, not the
  engine's wrapper weight (no script getter exists), and raw Lua `AnimWrapperWeightSetter` events bypass it.

Staging: the runners call their helpers (`lua.sh`, `cfev.sh`, `prof-*`, `setpose.sh`, `wrapper-off.sh`) from their own directory
and the rig scripts (`k.sh`, `look.sh`, `place.sh`, `vrec.sh`) from `$CF_RIG` (default `/tmp/cf-harness`), and preflight both
before sending input. Run `dev/harness/stage.sh` first: it copies every `*.sh`, `*.lua`, `*.py` here into the rig dir, prints
what was new or updated, and never touches or deletes rig-only files. Deploy `cfharness/init.lua` to z2e separately.

Launch: `steam steam://rungameid/1091500` with `XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1`.
Stop: `pkill -TERM -f "[C]yberpunk2077.exe"` (bracketed, or it matches the ssh shell).
Back up saves first (`saves-backup-*` checkpoints). Scripts assume `/tmp/cf-harness` on the Mac and `/tmp/h` on z2e.
