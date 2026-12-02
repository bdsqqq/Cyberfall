# fork notes

unofficial fork of [PhlompfDev/Cyberfall](https://github.com/PhlompfDev/Cyberfall) 2.0. upstream has no licence, so this is published for the author's review, not as a release. no binaries are attached; the plugin builds in CI (`.github/workflows/plugin.yml`) and the DLL is a workflow artifact (named `cyberfall_plugin.dll`; the game expects `cyberfall.dll`).

## what changed (branch `titanfall-faithful`)

the 2.0 numbers (wall kick speeds, 1.75 s limit, ~9.4 m/s wall speed, gravity) already match Titanfall 2's player settings. what differed was the rules around them. every added value is in `tuning/pilot.toml` with its source.

| change | before | now | basis |
|---|---|---|---|
| wall friction | speed above the wall cap was never reduced | decays at 4/s toward the cap | 5xp/parkour `sv_pk_wallrun_friction` (a reimplementation); 1500/4 = 375 u/s matches the recordings |
| entry speed (`host_entry_keep`) | 100% of into-wall speed turned along the wall | 0%: into-wall speed is lost | TF2 clips velocity to the wall plane |
| `hold_run_speed` | held any speed for the whole run | holds only up to the wall's own cap: bumps stay free, carried speed can decay | follows from friction |
| sink | gravity off, sink curve ignored input | after 1.5 s gravity is added on top of the sink curve | `wallrun_slipstarttime` 1.5 (engine convar) |
| stick input on the wall | ignored (only a steer-away threshold) | four 90 degree sectors: forward holds the 9.4 m/s goal, neutral or into-wall bleeds speed to zero, back brakes 2x harder, away drops you | zweek, "Jumping off walls is really complicated, actually" (Ronin client measurements); the 2x brake is my estimate |
| kick direction | forward boost followed the look direction | follows the move input; neutral stick is a plain 205 u/s push off; pressing into the wall takes 172 u/s x dot^2 off that push | same video (code on screen at 20:32: `vel += -wallNormal * wishdotwall * wishdotwall * inwardSpeed // 172`, only when `wishdotwall < 0`; the squared term points into the wall, leaving a net 205 - 172 = 33 u/s push for a full press). read from a video frame, not source code |
| bending walls | followed any normal | let go past a cos 0.8 change | `wallrun_angleChangeMinCos` |
| same wall | could be re-grabbed after 1 s | blocked until you land | TF2 has no timer |
| air moves | any wall touch, even without a run, gave back the double jump and air dash | only actually starting a wallrun does (TF2 `superjump_limitreset_onwallrun`) | your request; TF2 pilots refresh the double jump on wallrun, not on touch |
| weapons on a wall | free to shoot and reload during a run | shooting needs Dexterity, reloading needs Reload Mania (the perks that gate those actions in a slide); a reload under way is cut off when the run starts | `mod/r6/scripts/Cyberfall/WeaponGate.reds` reads the same `CanWeaponShootWhileSliding` / `CanWeaponReloadWhileSliding` stat flags vanilla reads for sliding, so other sources of those flags open the wall too. dashing's own perk (Steady Dash) does not unlock the wall |
| wall glue / lost-wall grace | 1.5 m/s / 0.2 s | 0.75 m/s / 0.1 s | estimate, halved; not from TF2 |

not changed: kick values, time limit, camera tilt, `host_kick_up_scale`. a wallrun start still refreshes the air dash too (Cyberpunk has one, Titanfall 2 pilots don't).

## evidence and limits

- `WeaponGate.reds` compiles against the 2.5 script bundle next to Magazine Reload, which also replaces `NoAmmoDecisions.ToReload`; the decompiled output shows the wall check running first and falling through to it. a deliberate type error in the file is caught by the compiler, so the check is live. it has not been run in game, and whether the cached ready/not-ready state lowers the weapon cleanly is the part most likely to need a fix.

- 246 tests pass (`cargo test -p pilot-core -p pilot-tuning -p cyberfall-bridge -p replay`), including scoring against the real Northstar recordings.
- gameplay feel is untested. the friction value comes from a reimplementation, not Respawn's own files.
- the same-wall and no-input rules are ported by reading convar names and descriptions, not decompiled code.
