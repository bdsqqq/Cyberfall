# fork notes

unofficial fork of [PhlompfDev/Cyberfall](https://github.com/PhlompfDev/Cyberfall) 2.0. upstream has no licence, so this is published for the author's review, not as a release. no binaries are attached; the plugin builds in CI (`.github/workflows/plugin.yml`) and the DLL is a workflow artifact (named `cyberfall_plugin.dll`; the game expects `cyberfall.dll`).

## what changed (branch `titanfall-faithful`)

the 2.0 numbers (wall kick speeds, 1.75 s limit, ~9.4 m/s wall speed, gravity) already match Titanfall 2's player settings. what differed was the rules around them. every added value is in `tuning/pilot.toml` with its source.

| change | before | now | basis |
|---|---|---|---|
| wall friction | speed above the wall cap was never reduced | decays at 4/s toward the cap | 5xp/parkour `sv_pk_wallrun_friction` (a reimplementation); 1500/4 = 375 u/s matches the recordings |
| entry speed (`host_entry_keep`) | 100% of into-wall speed turned along the wall | 0%: into-wall speed is lost | TF2 clips velocity to the wall plane |
| `hold_run_speed` | held any speed for the whole run | holds only up to the wall's own cap: bumps stay free, carried speed can decay | follows from friction |
| sink | gravity off, sink curve ignored input | with no move input the hold is 30% as strong; after 1.5 s gravity is added | `wallrun_noInputSlipFrac` 0.7, `wallrun_slipstarttime` 1.5 (engine convars) |
| bending walls | followed any normal | let go past a cos 0.8 change | `wallrun_angleChangeMinCos` |
| same wall | could be re-grabbed after 1 s | blocked until you land | TF2 has no timer |
| air moves | any wall touch, even without a run, gave back the double jump and air dash | only actually starting a wallrun does (TF2 `superjump_limitreset_onwallrun`) | your request; TF2 pilots refresh the double jump on wallrun, not on touch |
| wall glue / lost-wall grace | 1.5 m/s / 0.2 s | 0.75 m/s / 0.1 s | estimate, halved; not from TF2 |

not changed: kick values, time limit, camera tilt, `host_kick_up_scale`. a wallrun start still refreshes the air dash too (Cyberpunk has one, Titanfall 2 pilots don't).

## evidence and limits

- 246 tests pass (`cargo test -p pilot-core -p pilot-tuning -p cyberfall-bridge -p replay`), including scoring against the real Northstar recordings.
- gameplay feel is untested. the friction value comes from a reimplementation, not Respawn's own files.
- the same-wall and no-input rules are ported by reading convar names and descriptions, not decompiled code.
