# Cyberfall (fork)

Unofficial fork of [PhlompfDev/Cyberfall](https://github.com/PhlompfDev/Cyberfall) 2.0: Titanfall 2 wallrunning and sliding for Cyberpunk 2077. Upstream has no licence, so no releases here. CI builds the plugin DLL as an artifact (`cyberfall_plugin.dll`, rename to `cyberfall.dll`).

Needs RED4ext, redscript, TweakXL, Codeware. Settings: Mod Settings (`mod/r6/scripts/CyberfallLocal`) or upstream's CET menu, not both.

## Changes from upstream

- Wall friction: speed above the goal decays at 4/s.
- Stick sets the run: forward holds the goal, neutral or into-wall bleeds to zero, back brakes 2x, away drops you.
- Kicks follow move input, not look. Pressing into the wall takes `172 x dot^2` u/s off the push-off.
- Into-wall speed is lost on entry. Speed holding is capped at the goal.
- Gravity returns after 1.5 s. Walls bending past cos 0.8 let go. A wall stays blocked until you land.
- Only starting a run refreshes double jump and air dash, not touching a wall.
- Shooting on a wall needs Dexterity, reloading needs Reload Mania (`WeaponGate.reds`). A reload in progress is cut off.
- Mod Settings page for all Cyberfall settings, plus optional Dark Future stamina costs on wallruns (`CyberfallLocal`).
- Wall glue 1.5 to 0.75 m/s, lost-wall grace 0.2 to 0.1 s (estimates).

Unchanged: kick speeds, 1.75 s limit, 9.4 m/s goal, camera tilt.

## Sources

[zweek's wallkick video](https://youtu.be/Vk_RaEgux2Q), Respawn player settings and convars, 5xp/parkour. The 2x brake is a guess.

## Status

251 tests pass; the scripts compile against 2.5. Not yet run in game.

## Layout and building

`mod/` game files, `crates/` plugin, bridge and movement core, `tuning/pilot.toml` every number, `docs/` hooks and sources. Needs Rust, CMake, LLVM. `cargo test`; `scripts/install-dev.ps1` builds and installs.
