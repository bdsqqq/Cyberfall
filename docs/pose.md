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

## 5 Dec: what still animates under the pinned feet (profiler, rig; NOT a visual judgement)

`dev/harness/prof-run.lua` logs, every wallrun frame, the hips height, each foot's world height relative to the hips, and the
world Z of each foot bone's local X/Y/Z axes. Data: `docs/data/prof-Off.csv`, `prof-Glide.csv` (cols: dt, hips_z, L x.z, L y.z,
L z.z, R x.z, R y.z, R z.z, Lfoot-hips z, Rfoot-hips z, L x, R x). Run ~1.08 s, 63 frames.

| signal | Off | skate (pinned) |
|---|---|---|
| hips height bob | 0.144 m peak-to-peak, 1.8 Hz | 0.144 m, 1.9 Hz (unchanged) |
| right foot height rel. hips | 0.79 m range, 0.9 Hz | 0.07 m (pinned) |
| left foot height rel. hips | 0.60 m range | 0.43 m (includes the 0.1 s blend-in) |
| foot bone axis (X) world Z | range 1.8-1.9, 0.9 Hz | 0.9-1.4, 0.9-1.9 Hz (still cycling) |

Reading: foot POSITION is pinned, foot ROTATION (weightOrientation 0) and the hips bob still follow the walk clip at its own
cadence (0.9 Hz = 1.8 steps/s). That is a candidate for "the feet still try to walk": the toes and ankles keep cycling, and the
body bobs at the stride rate. Test of an orientation target through the same event (rig, standing, left foot, asked 60 deg about
vertical): slot orientation changed from the rest value to a different one while the event was alive and returned to the exact rest
value on removal (0.144,-0.677,0.480,-0.539), so the engine honours foot orientation. Whether it reached the requested angle was not
measured, and the earlier judged foot-orientation try (mode E) used the wrong frame (an ankle fold).

Next (needs the machine): measure the foot rotation relative to the shin in the rest pose, so a requested world rotation can be built
from the measured rest rotation (flat sole on the wall plane) instead of a guessed frame; then re-profile: foot axes should go flat
(sd near 0) while pinned. Also hold the hips bob (the hips slot cannot be moved from script; the bob may need a camera/body offset
or the asset route).

Correction (5 Dec, research A3, `docs/research/a3.md`): the table above overstates pinning. After the first 100 ms the glide feet move
39/45 mm relative to the hips, but both still move ~140 mm in world Z, so the capture does not show world pinning. Hip bob comes from the
gait clips themselves (they animate `Hips` before IK), so no script input stops it; only a replaced clip does. See `docs/research/` and
`dev/asset-proto/` (offline prototype, untested in game; the packed `.archive` is not committed, rebuild with `tools/make.sh`).

## 5 Dec: asset-route modes (compiled, NOT RUN IN GAME)

Pose settings for the `dev/asset-proto` test (steps in `dev/asset-proto/README.md`). Default stays `Glide` (D). All four keep the
wall hand (position only) and release like the others, plus a delayed second clear of the wrapper.

| setting | mode | legs | hand |
|---|---|---|---|
| `Clip` | 8 | wrapper `cyberfall_wallrun` = 1 (hips + legs held), no foot IK | yes |
| `ClipLegs` | 9 | wrapper `cyberfall_wallrun_legs` = 1 (legs held, hips bob), no foot IK | yes |
| `ClipIK` | 10 | `cyberfall_wallrun` + skate foot IK | yes |
| `ClipHold` | 11 | no wrapper; `slide` float held from jump entry to release (1.0 s give-up with no run) | yes |

Without `CyberfallWallrunLegs.archive` installed, 8 and 9 behave like `Hide` minus the hiding (hand only) and 10 like `Glide`.
Harness: `dev/harness/clip-test.sh` (wall A/B, profiles + 70 degree video), `clip-ground.sh` (ground control), `prof-sum.py`.

