# Cyberfall (fork)

Unofficial fork of [PhlompfDev/Cyberfall](https://github.com/PhlompfDev/Cyberfall) 2.0: Titanfall 2 wallrunning, wall kicks and a momentum slide for Cyberpunk 2077. Upstream has no licence, so no releases here. Pure redscript and TweakXL, no DLL.

Needs redscript, TweakXL and Mod Settings. Install: copy `mod/r6` into the game folder.

## What it does

- Wall friction toward a goal speed; the stick sets the run (forward holds it, neutral or into the wall bleeds it, back brakes, away drops you).
- Kicks follow the move input, not the look. Pressing into the wall weakens the kick.
- Gravity returns after 1.5 s; walls bending away let go; a wall stays blocked until you land.
- Only starting a run refreshes double jump and air dash.
- Shooting on a wall needs Dexterity, reloading needs Reload Mania.
- Landing slides, with Titanfall's decay.
- Body: on a run V's legs are hidden (the walk cycle can't be stopped from script) and the wall-side hand reaches to the wall. Mod Settings has other pose modes for testing.
- Mod Settings: wallrunning, requires Air Dash, speed %, camera tilt, momentum slide, body pose. Wallruns and kicks charge stamina costs, so Dark Future applies.

## Layout

`mod/r6/scripts/Cyberfall` the controller (`Pilot*.reds`), the game hooks, `Tweaks.reds` loader. `mod/r6/tweaks/Cyberfall/pilot.yaml` every number, with sources. `crates/` the Titanfall reference simulation and its tests. `docs/` the rewrite log, probe and sensor notes. `dev/` the state probe, never shipped.

Tags: `plugin-final` the last build with the Rust plugin; `rust-oracle` regenerates `Golden.reds` and `Constants.reds`.

## Status

Compiles against the 2.5 scripts; the controller matched the old plugin over 6900 wall frames in game. The no-DLL build, the yaml loader, the contact sensor and the probe have not run in game. Event log: `CFEV` lines in CET's `gamelog.log` (`tools/extract-log`). Checks: `cargo test -p pilot-core -p pilot-tuning -p replay`, `tools/check-tweaks`.
