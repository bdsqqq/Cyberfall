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
- f1 session (`/tmp/cf-research/f1/plan.md`): `prof2.lua` logs every frame (not only `Running()`) into preallocated
  per-column arrays and formats nothing until `prof-get.sh` calls `PF2_DUMP()`. Columns: `running`/`air`/`mark` flags, hips
  relative to the player origin, hip-to-foot distance, knee flexion, foot axis, plus `flags` (1/2 knee triangle clamped per
  foot, 4 gap: frames missed before this row so vz/speed are `nan`, 8 first row), missed-frame count and the sampler's own
  cost in microseconds (`os.clock` delta). Sample and hook errors are counted separately (`PF2_ERR_S`, `PF2_ERR_H`).
  `prof-get.sh` removes the old CSV first and writes atomically; exit 0 ok, 1 sampler errors (quarantine), 2 fetch/IO
  failure (no file), 3 no frames, 4 status lost after saving. `prof2-sum.py` (`--judge still|moving|switch|sprint|gait|base`)
  prints a `coverage` line (enough contiguous frames? H0 needs a >= 1.5 s run by elapsed time) separately from the
  `criterion` verdict; NO COVERAGE is not FAIL. Air/sprint/gait windows are contiguous blocks (gaps > 0.1 s split them).
  E2b `moving` needs a steady win (>= 80% of 0.5 s sub-windows), >= 20 frames over >= 1.5 s, verified standing, and
  `--writes` > 0. E3a `switch` needs continuous slow walking (0.3-2.5 m/s) on both sides of the mark and a `--sham` trial
  (mark only, no wrapper event: `E3A_SHAM=true`); it compares phase-matched (one gait period back) residuals and passes only
  when the real trial beats the sham by max(0.01 m, 3 x the sham's spread).
- LocoProbe writers (`LocoProbe.reds`, dev flat `Cyberfall.locoWriter`): two keys, fail closed. `e2b-N.lua` sets the flat AND
  calls `Game.CfLocoWriterArm(player, N, secs, setFall)`, erroring unless both took; the game enforces a deadline (<= 30 s),
  scope (1-4 standing on the ground, 5 Running wallrun air frames) and a generation check on writer 4's delayed callback.
  `e2b-0.lua` disarms (flat 0, locoSetVz false, `CfLocoWriterDisarm`) and errors unless the readback shows `armed=0`; a
  disarm queues one neutral `playerLocomotion` write (measured speeds, `fall` 0 if writer 5 set it). There is no graph
  readback: the session's `gait` step checks that the legs walk normally afterwards; if not, reload a disposable checkpoint
  (never save during a probe). `e2a.lua` field assignments are Codeware coercion diagnostics, not float-field proof.
- `run-f1.sh` is an acquisition runner (it does not branch on results): H0 ladder (every attempt kept as `f1-h0-N.*`,
  CFEV tags `<nonce>-<step>-<attempt>`, `cfev.sh slice` emits only the last complete interval of a tag), E1a/E1b via
  `$F1_HOOKS` (default `dev/harness/hooks`; preflighted: SKIP without the f2b artifacts, ERROR when artifacts exist but a
  hook is missing), E2a, E2b (control, CET x3, writers 1-4, 5 and 5f with `fall`=1), gait recovery, E3a sham + real, clip.
  Each session writes a new run dir `$CF_F1_OUT/<nonce>` (default `$CF_RIG/f1/`). The writer is disarmed and verified at
  start, before the no-writer control and after every writer step; a failed verification aborts (exit 2). Any trial
  ERROR (acquisition, keys, placement, arm, summarizer exit other than 0/1/3) makes the exit 2; cleanup runs every restore
  step independently (writer, keys, walk toggle, CF_TICK, raw wrappers, thrusters, exact Speed %, pose, wrapper readback,
  camera pitch) and any failure there also makes it 2. Exit 4: no harness error but a wrapper/hold leak.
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
