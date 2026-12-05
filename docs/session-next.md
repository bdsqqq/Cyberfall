# next rig session (written 5 Dec, nothing here has run)

0. wake z2e. verify saves vs `saves-backup-20261204-141940` (hash), remove stale rig files if the 5 Dec shutdown cleanup did not finish
   (`r6/tweaks/Cyberfall/cyberfall-harness.yaml`, `mods/cfharness`), then install the current build + new `cfharness/init.lua`.
   `dev/harness/stage.sh` copies the harness to `/tmp/cf-harness`. `wrapper-off.sh` clears both wrappers at any time.
1. baseline: `fingerprint.py` on a fresh Off run (>=1.5 s); expect jump_sprint (docs/research/f2a.md).
2. thruster trap (`dev/asset-proto-thr/README-thr.md`): E1a ground probe, then wall. needs `CyberfallThrusterLegs.archive` rebuilt (`tools/make-thr.sh`).
   hooks: `dev/harness/hooks/e1a.sh` (ground probe: stock control, held + mid-state wrapper toggle, StandEnter exit) and
   `dev/harness/hooks/e1b.sh` (wallrun in pose `Thruster`, `ThrusterMode.reds`); run-f1.sh calls both, per-phase ranges in `f1-e1X.txt`.
3. `playerLocomotion` writer probe (B6: `Cyberfall.locoWriter` 0-5) and `sickLocomotion` control (priority + mid-clip swap).
4. wrapper animset (`dev/asset-proto`, jump_sprint included): `clip-ground.sh`, then `clip-test.sh`.
5. fallback: graph patch (docs/research/a2.md 4A). then foot orientation on top of whichever wins.
After every session: `restore-saves.sh`, remove rig files, record the install in the staging README.
