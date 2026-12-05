# body pose on the wall, and which way a run goes

NOT RUN IN GAME. Design by Fable (read-only plan), code by the assistant. Everything below that says "estimate"
or "needs a game run" is exactly that.

## problem

On a wallrun V's legs played the walk cycle while V floated beside the wall, and a run always continued the
entry velocity, with the stick unable to turn it around.

## body

Engine IK targets (`IKTargetAddEvent`, same API vanilla uses for the arms in `ClimbEvents`) on the feet and, with
free hands, the wall-side palm, over a vanilla "falling" animation signal (`inAirState`, `InAir`, `Fall`). Vanilla
air states are kept; no state is added.

Four modes, picked per run in blocks of 6 by the `Body pose (test)` setting (`Cycle`), named on screen:

| | mode | what runs |
|---|---|---|
| A | off | nothing (the control) |
| B | fall | the fall signal, once, 0.10 s into the run |
| C | step | B, plus a fixed target per foot plant, hand re-placed per step |
| D | glide | B, plus one target per limb that follows V, offset rewritten each frame |

Gait is tied to distance: stride `clamp(0.90 + 0.12 v, 1.10, 2.10)` m, feet alternate, a planted foot holds its
world point, targets are clamped to leg reach. Body numbers (hip, leg, shoulder, arm lengths) are estimates for
the 1.8 m capsule. Feet run armed or not; the hand only with both hands free (`WeaponGate.reds` is unchanged).
A kick releases every target and pushes `DoubleJump`.

Cleanup: targets are released on every exit (run end, kick, early returns, `OnExit`, new `OnForcedExit`, any
ground state, wallrunning switched off), plus a backstop `Tick` on every locomotion frame and a delayed flush for
targets younger than two frames (their handle may not exist yet). A leak logs `pose_leak`.

## direction

Kept: a run continues the entry velocity along the wall (Titanfall 2 does the same). Fixed: the stick against the
run brakes at `friction * brakeScale`, then below `stallSpeed` accelerates the other way (zweek, about 13:45);
a turning run does not stall out, and the run-speed hold gives nothing back while turning. The stick is read in
the camera's frame, not the body's. About 0.23 s to reverse from 6 m/s. Rust reference: tag `rust-oracle-turn`.
Neutral and into-wall friction are deliberately unchanged until the new `sec` counts say otherwise.

## what the first session must settle

1. Do `ikLeftLeg` / `ikRightLeg` exist, and does the player's graph honour script IK in air states?
2. Does `Fall` replace the walk cycle while the state stays `jump` / `doubleJump`, for the whole run?
3. How often is an entry backward or sideways to the camera, does the body lag the camera, does the turn feel right?

Log lines: `pose_caps`, extended `run_start` / `run_end`, `pose_kick`, `pose_api`, `pose_leak`, `pose_sample`,
`flight_end.ik`.

## session 4 Dec (rig runs, judged from recorded frames by a vision model; none of it by the player yet)

Levers tried in game on z2e, all with the camera pitched down:
- `HoverJumpData` state 1 at run start: knees tuck briefly, then the walk-like swing returns. Pre-entered before the sprint: same.
- `Scene.tier` 3: legs occluded, arms stretched and lifted (would break the hand pose). Dropped.
- A pushed `Dodge` event from Lua: no visible effect, so Lua-pushed events may not match vanilla's.
- IK request priority 200 instead of -100: looks closer to no IK than -100. Reverted.

IK-only modes, per the judge: C slow glide (stride base 1.50, low foot) is the clearest use of the wall (2 reaches in
1.03 s against 3 for the old glide); D skate (two fixed feet) is calmer, a held stance with one knee flex, but reads
less like a wallrun. The knee still pumps with C, as predicted (the solver's pole is the animated knee).
Self-test: 5539 pass, 0 fail in game with the corrected expectations.

Untried: E5 (override `playerLocomotion` each frame to hold `Jump/fall`), foot orientation (weight 1).

## session 4 Dec, later: hiding the legs works (judged from recorded frames, not by the player)

The visible legs in first person are clothing garment meshes plus the first-person torso garment (`t0_000_pwa_fpp__torso`),
not the skinned `thighs`/`calves`/`feet` first tried. Mode G (`Hide`) switches those off for the run and back on at every
release (Tick backstop included). Judge: no legs visible for the whole run at 68 degrees pitch; no torso loss, hole or pop
noticed at 25 and 45 degrees; pants and shoe snap off at entry and a knee returns about 0.2 s after exit. Hands intact.
Not tested: weapon drawn, other outfits (other V body: `pma` names are in the filter but untested), vehicles, scenes.
Graph levers (hover, Scene.tier, playerLocomotion override, IK priority, sink) did not stop the walk cycle.
