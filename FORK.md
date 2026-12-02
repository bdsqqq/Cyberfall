# fork notes

unofficial fork of [PhlompfDev/Cyberfall](https://github.com/PhlompfDev/Cyberfall) 2.0, branch `titanfall-faithful`. upstream has no licence: no releases here. CI (`windows-2022`) builds the DLL as an artifact named `cyberfall_plugin.dll`; the game wants `cyberfall.dll`.

## changes

- wall friction: speed above the goal decays at 4/s
- stick sets the run: forward holds the goal, neutral or into-wall bleeds to zero, back brakes 2x, away drops you
- kicks follow move input, not look; pressing into the wall takes `172 x dot^2` u/s off the push-off
- into-wall speed is lost on entry (`host_entry_keep` 0); speed holding is capped at the goal
- gravity returns after 1.5 s; walls bending past cos 0.8 let go; a wall stays blocked until you land
- only starting a run refreshes double jump and air dash, not touching a wall
- shooting on a wall needs Dexterity, reloading needs Reload Mania (the slide flags); a reload in progress is cut off (`WeaponGate.reds`)
- glue 1.5 to 0.75 m/s, lost-wall grace 0.2 to 0.1 s (estimates)

unchanged: kick speeds, 1.75 s limit, 9.4 m/s goal, camera tilt, `host_kick_up_scale`. the air dash refresh on a run start stays (TF2 pilots have none).

## sources

[zweek's wallkick video](https://youtu.be/Vk_RaEgux2Q) (input sectors, kick model, inward term), Respawn player settings and engine convars (slip time, bend angle), 5xp/parkour (friction 4). the 2x brake is a guess.

## status

251 tests pass. the weapon gate compiles against the 2.5 scripts. nothing here has been run in game.
