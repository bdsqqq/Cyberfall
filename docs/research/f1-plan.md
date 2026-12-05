# f1: stopping the leg cycle on a wallrun — plan for the next rig session

plan only. nothing here ran in game; no repo edits; z2e untouched. `V:` = `/tmp/mods-build-wGhUap/decomp/vanilla.reds`,
`LS:` = `/tmp/cyberfall-anim-data/derived/graph/player_locomotion.statemachines.txt`, `L:` = `…tree.slim.txt`.

## bottom line

1. **there is no vanilla redscript to wrap for `playerLocomotion`.** `rg 'new AnimFeature_PlayerMovement|n"playerLocomotion"|SetVerticalSpeed\('`
   over the decompile hits only the declaration (V:295309–295321: native class, setters `SetSpeed`, `SetVerticalSpeed`,
   `SetFacingDirection`, `SetMovementDirection`). the writer is native. the F variant survives only as "a different
   dispatch of our own write" (H2), and E5 may never have written anything (see H2a).
2. **new top candidate: the `AirThrusters` graph state is a trap.** entered from any state on `AirThrusterData.state`
   edge to 1 (LS:7, script class V:296376, vanilla writer V:556298–556300), and its ONLY outer exit is event
   `StandEnter` (LS:79–80) plus the any-state jump/dodge events. `HoverJump`, which was tried, has three extra exits
   (LS:89–93) and its Recovery clip fires `thruster_end` → Ground (L:3270); AirThrusters' Recovery has no loop event
   (L:2913). so the reason hover "tucked then walked" does not apply. it needs only 3 clips replaced
   (`thrusters_start/loop/end`) to show the fall pose, against 27+ gait and jump clips for candidate A, and it does
   not care whether the run is in Ground or Jump.
3. **the 1.08 s rig run is probably not showing Ground gait at all** (inference from existing tables, not a fit):
   measured hips bob 144 mm and foot lift L 0.60 / R 0.79 m match `jump_sprint` (145 mm, 0.53 / 0.75 m, 1.30 s long)
   far better than `fpp_sprint_0` (43 mm, 0.57 / 0.46 m) (`derived/anims/player_locomotion.gait.tsv:29–30`). player
   runs last up to 1.75 s and do reach gait. every experiment below therefore needs runs ≥1.5 s, or two windows.

## measurement fixes first (H0, 10 min, blocks everything else)

`prof-run.lua` logs hips WORLD z, so the capsule's own arc is inside the "bob", and it only logs while `Running()`.
- `prof2.lua`: add player origin z, `vz`, horizontal speed, hip→foot distance per foot, and log from the Jump key
  (flag column `running`). derived per frame: `hipsRel = hips.z − player.z`; knee flexion from hip→foot distance `d`
  by the law of cosines with thigh/shin lengths from the rig (flexion = 180 − interior).
- re-baseline Off on a ≥1.5 s run (`wall.sh` with longer HOLD / shallower THETA). report two windows: 0–0.6 s and >0.6 s.
- **pass criteria used below (window: run frames after 0.30 s):** hipsRel p2p ≤ 0.03 m (baseline 0.144); foot−hips z
  range ≤ 0.08 m per foot unpinned (baseline 0.60 / 0.79); hip→foot distance range ≤ 0.05 m, i.e. knee flexion range
  ≤ 10° and value inside 20–70° (baseline distance 0.33–0.91 m); foot X-axis world-z range ≤ 0.2 (baseline 1.8–1.9).

## ranked hypotheses, each with its cheapest decisive experiment

| # | hypothesis | experiment (<10 min) | pass |
|---|---|---|---|
| H1 | AirThrusters trap holds a still lower body for the whole run, from any state | E1a ground probe, script only. E1b wallrun with the 3-clip set | below |
| H2 | a `playerLocomotion` write can win with a different dispatch, so `Jump/fall` holds | E2a readback, E2b standing speed probe over 5 writers | below |
| H3 | (A) gated same-name animset swaps live clips | E3a vanilla `sickLocomotion` wrapper as zero-asset control, E3b proto ground test | below |
| H4 | (C) calibrated foot orientation flattens foot rotation | only as an add-on after H1/H2/H3 fix hips and knees; it cannot fix either | foot axis range ≤ 0.2 |
| H5 | (D) graph patch with a masked `fall_loop` override | deterministic fallback, no cheap probe; a2 §4A is the recipe | all four criteria |
| H6 | (B) held `slide` | skip: stock pose is near-seated, rear knee 134–141° (b2 §2). run only if H1–H3 and H5 are all blocked | — |

### H1 AirThrusters trap (new)

mechanism: `ANY -> AirThrusters if AirThrusterData.state edge to 1 [dur 0, prio 0]`; inner Startup (`thrusters_start`
0.833 s) → Loop (`thrusters_loop` 3.03 s, feet lift 0.11 / 0.06 m, knee interior 100–119°) on the node's own loop
event; `Fall` or state→0 → Recovery, which then just sits. `player_base` never reads this feature (REPORT §6), so
camera and arm layers do not change state. exits we control: `StandEnter` (0.20 s blend to Ground), or `DoubleJump`
(the kick already pushes it). risks: entry is a 0 s snap; unarmed arms come from the thrusters clip; stock
`thrusters_start` moves the legs once (hips 142 mm); vanilla pushes `Fall` when the PSM goes jump→fall.

- **E1a (script only):** stand at the test spot, `prof2` on. `./feat.sh AnimFeature_AirThrusterData state 1 AirThrusterData`,
  wait 1.0 s, then hold W+LSHIFT 3 s on flat ground. control: same without the feature.
  pass: foot−hips z range ≤ 0.15 m per foot over the last 2 s of sprinting (control ≥ 0.40 m), and it stays so until
  the keys are released. hips bob is NOT a discriminator here (sprint clip 43 mm, thrusters loop 44 mm).
  then `./ev.sh StandEnter`: gait returns within 0.3 s. if the Lua event does nothing (Lua `Dodge` did nothing before),
  stop and re-enter stand; vanilla pushes `StandEnter` itself (V:551633).
- **E1b (wallrun, needs tonight's archive + patch):** wrapper `cyberfall_thr` on at BeginRun, then state 1; on Release:
  `si.PushAnimationEvent(n"StandEnter")`, state 0, wrapper 0; if still airborne push `Fall` + `StraightToFall` on the
  next frame so Ground → Jump enters `fall` directly (LS:245 is the enabled inner entry). run ≥1.5 s, Pose Off, then Glide.
  pass: all four criteria; plus no one-frame foot jump > 0.25 m at entry (snap check) and gait back ≤ 0.4 s after landing.

### H2 `playerLocomotion` writer (the F variant)

what vanilla script does write, for ordering: `LocomotionStateMachine.inAirState` true in `LocomotionAirEvents.OnEnter`
(V:281207–281209) and false in `LocomotionGroundEvents.OnEnter` (V:281154–281156); events `InAir` (V:281210, read by
nothing), `Fall` (V:284539), `Land` (V:288034), `StandEnter` (V:551633); `Landing` every air frame (V:281307–281310).
so in an air state `inAirState` is already 1 and no `Land` arrives. the single condition that pulls V out of
`Jump/fall` is `playerLocomotion.verticalSpeed > -1` (LS:255). **only `verticalSpeed` needs to be spoofed**; `inAir`
is read by two Jump→Ground edges that also need `Land` (LS:45, 50), so it is irrelevant here.

what E5 did (`dev/harness/e5on.lua`): from CET `onUpdate`, `NewObject('AnimFeature_PlayerMovement')`,
`SetVerticalSpeed(-3)`, `f.speed = 0`, `f.inAir = true`, then `AnimationControllerComponent.ApplyFeature`, which is a
QUEUED entity event (V:57605–57611). two untested weaknesses: (1) the graph compares `inAir` as a float (`Less 0.5`),
so assigning `true` may throw, and `init.lua` wraps `CF_TICK` in `pcall`, so the `ApplyFeature` line may never have
run; (2) a queued event from CET's tick is one ordering out of several. E5 also had no positive control.

- **E2a readback (1 min):** `lua.sh "local f=NewObject('AnimFeature_PlayerMovement'); f:SetVerticalSpeed(-3); f.speed=6; local ok,e=pcall(function() f.inAir=1.0 end); return GameDump(f)..' | '..tostring(ok)..tostring(e)"`.
  tells us the real field names and types, and whether E5's tick could have thrown. also try `f.inAir=true` the same way.
- **E2b standing speed probe (positive control E5 lacked):** V stands still, native speed is 0. each frame write
  `speed = 6` (and nothing else). if a write wins, Ground leaves Idle (`speed >= 0.02`, LS:114) and the legs walk in place.
  pass for a writer: foot−hips z range ≥ 0.15 m while standing (idle baseline ≤ 0.02 m). writers, 1 min each:
  1. CET `onUpdate` + `ApplyFeature` (E5's route, types fixed).
  2. same with the `delay` argument 0.001 and 0.02 (hunch: delayed setters are applied inside the animation
     controller's own update, after the native movement write).
  3. redscript, `si.SetAnimationParameterFeature(n"playerLocomotion", f)` (synchronous native, V:236663) in the
     existing `LocomotionEventsTransition.OnUpdate` wrap (`Slide.reds:82`), BEFORE `wrappedMethod`.
  4. same, AFTER `wrappedMethod`.
  5. redscript from a `DelaySystem` next-frame callback re-armed every frame.
  record for each: wins every frame, flickers (range between 0.02 and 0.15, or visible shimmer), or never.
- **E2c (only if a writer wins steadily):** from `JumpEvents.OnEnter` to Release write real speed + `SetVerticalSpeed(-3)`
  each frame with that writer and set float `fall` = 1 (selects `fall_loop`, hips 13 mm, L:1888–1896; reset to 0 on
  Release or Slide End cannot leave, LS:26, 100). pass: all four criteria on a ≥1.5 s run; landing still plays.
  redscript cannot set fields the script class does not declare; `verticalSpeed` and `speed` have setters, which is all E2c needs.

### H3 candidate A, with a free control first

`player_locomotion_sick.anims` (priority 128, var `sickLocomotion`) ships same-name `fpp_idle_stand` and
`fpp_walk_slow_0` beside the base set at 200 (`derived/ma_fpp.key.txt`). that is a vanilla instance of the mechanism
the proto relies on, so assumptions 1 and 2 can be tested before any custom file is loaded.
- **E3a:** walk slowly, `prof2` on, queue `AnimWrapperWeightSetter{key='sickLocomotion', value=1}` mid-stride.
  pass: hipsRel mean or foot cadence changes within 0.3 s without stopping (mid-clip swap works). if it changes only
  after stop/start, swaps need a state entry: A must set the wrapper before the clip starts (at jump entry).
  caveat: this wrapper also drives an upper-body override (L:783–785); judge the legs from the numbers only.
- **E3b:** proto README steps 1–4 unchanged. pass: all four criteria in BOTH windows (jump clips and gait).

## decision tree for the session

1. H0 re-baseline (≥1.5 s run, two windows). if hipsRel p2p is already < 0.05 m, the "hips bob" was the capsule arc:
   drop the hips criterion and keep feet/knee.
2. E1a. pass → E1b. E1b pass → H1 is the route: anatomy gate on the held stance, armed/unarmed, both sides, kick, forced exit.
   - E1a fail, state never entered: retry the edge from redscript (`si.SetAnimationParameterFeature`), after writing state 0 one frame earlier.
   - E1a fail, enters then gait returns: log which vanilla event preceded it (`Jump`, `Dodge`, `StandEnter`); if it is `StandEnter` on sprint start, H1 still holds in air: go to E1b anyway.
   - E1b fails only on entry snap: author `thrusters_start` as a 0.2 s ease into the pose, or enter 1 frame after foot IK starts.
   - E1b fails on arms unarmed: copy arm tracks from `jump_loop_0` into the three clips (same tool).
3. E2a + E2b in the same boot (they are cheap and independent of H1). a steady winner → E2c; it is the only route with
   no archive at all, so prefer it over H1 if both pass. flicker or no winner → close F for good and write it in method.md §5.
4. only if H1 and H2 both fail: E3a → E3b (A). A fails on priority → try 100; fails on mid-clip swap → wrapper on at jump entry; fails on coverage → list the clips still seen by fingerprint (below) and add them.
5. A fails too → H5 graph patch (D), masked `fall_loop` override gated by `WrapperValue`, a2 §4A.
6. whatever wins: run C (foot orientation, measured rest rotation) on top and re-profile the foot axis rows.

## what a sub-agent can prepare tonight, offline

1. `prof2.lua` + `prof2-sum.py` (columns and criteria above, prints PASS/FAIL per criterion and per window), plus
   `prof-any.lua` (logs without `Running()`), and a `wall.sh` argument set that gives ≥1.5 s runs.
2. **clip fingerprint, no rig needed:** with `dev/asset-proto/tools/fk.py`, sample hips-relative ankle z for
   `jump_sprint`, `jump_0`, `fall_jog`, `jump_double`, `fpp_sprint_0`, `fpp_jog_0`, `jump_loop_0`, `fall_loop` and fit them
   (time offset per segment) to columns 9–10 of `docs/data/prof-Off.csv`. output: which clip sequence the measured run
   played. this settles proto assumption 3 from data we already have, and gives tomorrow a state readout for every run.
3. H1 asset: extend `tools/build.py` with a `thr` variant: `thrusters_start`, `thrusters_loop`, `thrusters_end` =
   full-body `fall_loop` frame 0 (keep names; start ~0.2 s), male + female, wrapper `cyberfall_thr`, priority 127, own
   `.archive` + `.archive.xl`; run `make.sh` and the re-read check.
4. H1 script patch (as a `.patch` under `/tmp/cf-research/f1/`, not applied): Pose mode `Thruster`, enter/exit as in E1b,
   Tick backstop that pushes `StandEnter` and clears the wrapper, `pose_leak` line if state 1 outlives the run.
5. H2 script patch: tweak `Cyberfall.locoWriter` 0–5 selecting the E2b writers, plus `e2a.lua`, `e2b-N.lua`, `e3a.lua` one-liners.
6. `run-f1.sh`: the session in order (H0, E1a, E2a, E2b×5, E1b, E3a), each step writing `f1-<step>.csv` and the summary line.

## limits

graph facts are from the extracted 2.5 dump; runtime ordering, wrapper timing and whether Lua-pushed events reach the
graph are unverified. the `jump_sprint` reading is a table comparison, not a fit (item 2 above does the fit). the
`delay` hunch has no source behind it. AirThrusters' quest use (thruster boots) was not traced: keep the clip set
wrapper-gated so the vanilla sequence is untouched.
