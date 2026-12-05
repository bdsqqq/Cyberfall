# asset-proto: wallrun legs via a gated animset (dev only, not shipped)

Built offline 5 Dec; **nothing here has run in game** (the mod-side wiring compiles; it has not run either). A new ArchiveXL animset swaps the Ground first-person gait clips
for a still lower body while a wrapper is set. The point is to stop the walk cycle under V during a run without editing the graph.

## what is in it

- `archive/pc/mod/CyberfallWallrunLegs.archive` contains 4 animsets in `cyberfall\animations\`. Each one holds 35 clips:
  - the 27 the Ground FPP state machine samples: `fpp_walk_slow_{0,045,…,315}`, `fpp_walk_fast_*`, `fpp_jog_*` and
    `fpp_sprint_{0,left,right}` (`derived/graph/player_locomotion.sm_clips.txt`, SM #55). Positive control only.
  - the 8 the Jump machine's inner `jump` and `land` states (and `optional_overlap`) sample: **`jump_sprint`**, `jump_0`, `jump_90`,
    `jump_180`, `jump_270`, `jump_idle`, `fall_jog`, `jump_idle_climb_fail` (sm_clips L19, L61–62). `jump_sprint` is what the legs
    play on our wallrun (c1 fingerprint: female `jump_sprint` at 0.997×, foot-height RMS 8.5 mm, not a Ground clip). The siblings
    are picked by the same switches (speed ≤5.4 → `jump_0`, strafe-yaw sector → `jump_90/180/270`, idle → `jump_idle`, `fall>0` →
    `fall_jog`, spatial flag → `jump_idle_climb_fail`), so leaving them out would let a slower or angled approach bypass the swap.
    Not included: `landing_damaged`, `landing_hard`, `landing_to_crouch` (special lands), `wallrun_prepose_l/r` (no payload in the
    extracted sets), the `Jump/fall` loops (`fall_loop`, `jump_loop_*`) and `Double`/`Charge_jump` (`player_exploration.anims`).
  Names, durations, frame
  counts, foot events and float tracks are the vanilla ones (`base\animations\player\{male,female}\body\player_locomotion.anims`,
  basegame_1_engine), as are all arm, hand, spine, head and camera keys. Only the lower body is replaced, by frame 0 of
  `fall_loop` (`player_exploration.anims`, same rig, matching body type).
  - `cf_wallrun_hold_{ma,wa}`: legs, leg-IK controls (`leg_*_ik`, `Torso_*Leg_*`) and hips are constant. `Spine` and
    `Torso_Hips_Offset_JNT` are re-solved so the upper body and the rig's hips driver match vanilla in model space (offline:
    ≤0.43 mm / 0.04° on arms, hands and head for Ground clips, ≤1.04 mm / 0.11° for the jump clips; hips driver = held `Hips` to ≤0.9 mm).
    Held means constant rotation everywhere; on `jump_90`/`jump_270` the held lower body also translates rigidly 305/131 mm with
    `Torso_COG_Control_JNT` (those clips move the COG sideways; the hold keeps hips under the chest), and 3 mm on `jump_sprint`.
  - `cf_wallrun_legs_{ma,wa}`: legs and leg-IK controls are fixed relative to the vanilla hips driver. The hips keep their bob, and the upper body is identical to vanilla. Use this one as a diagnostic.
- `archive/pc/mod/CyberfallWallrunLegs.archive.xl`: `animations:` entries on `root` of `player_{ma,wa}_fpp.ent` and the
  `_ep1` entities, priority 127 (vanilla locomotion is 200, variant sets 128), gated by `vars: [cyberfall_wallrun]` or
  `[cyberfall_wallrun_legs]`.
- `WrapperToggle.reds.txt`: the original toggle (`AnimWrapperWeightSetter`, as in UTPP `utpp_body.reds` L46–61). **Superseded:**
  the mod now has it (`Pose.reds`: `CfWallrunLegsWrapper`, `CfWallrunLegsOnlyWrapper`) and wires it in through the `Clip*`
  pose modes (below). Do not copy this file into `r6/scripts`; its global names would collide.
- `tools/`: rebuild with `tools/make.sh <scratch> dev/asset-proto` (needs `/tmp/cyberfall-anim-data/json` and the
  wk.sh WolvenKit 9.1 setup). The script decodes, edits and re-encodes `animAnimationBufferCompressed`, re-converts the files with WolvenKit, packs them, unpacks them and compares the result.
  The clip list is `GAIT` + `JUMP` in `tools/build.py`. `tools/verify_sets.py <tools> <json_root> <reread_dir> <prev_json_dir>`
  checks the re-read sets per clip against vanilla (untouched channels and float tracks byte-equal, model-space deviation per
  region, held-bone motion) and that the Ground clips are byte-identical to an earlier build.

### what each added clip animates (vanilla → hold / legs; max rotation / max translation from frame 0, local channels)

`bonetable.py` over the re-read sets; arms and hands are unchanged in all variants (raw keys byte-equal, so not repeated).
male (`ma`); female values are within a few degrees/mm (see `docs/research/b4.md`).

| clip | dur s | arms | hands | hips | legs | leg-IK controls |
|---|---:|---|---|---|---|---|
| `jump_sprint` | 1.300 | 109°/223 mm | 78°/0 | 35°/189 → 0°/3 / vanilla | 137° → 0 / 0 | 178°/2178 mm → 0°/3 / 35°/732 |
| `jump_0` | 1.033 | 86°/6 | 48°/0 | 40°/189 → 0 / vanilla | 82° → 0 / 0 | 142°/1880 → 0 / 40°/827 |
| `jump_90` | 1.033 | 78°/0 | 53°/0 | 13°/307 → 0°/307 / vanilla | 89° → 0 / 0 | 96°/1675 → 0°/307 / 13°/330 |
| `jump_180` | 0.933 | 47°/0 | 15°/0 | 31°/91 → 11°/91* / vanilla | 87° → 0 / 0 | 109°/597 → 0 / 31°/427 |
| `jump_270` | 1.033 | 57°/0 | 78°/0 | 36°/217 → 0°/132 / vanilla | 85° → 0 / 0 | 96°/1589 → 0°/132 / 36°/903 |
| `jump_idle` | 3.333 | 85°/4 | 63°/1 | 26°/268 → 0 / vanilla | 79° → 0 / 0 | 48°/594 → 0 / 26°/584 |
| `fall_jog` | 0.700 | 67°/8 | 59°/0 | 15°/182 → 0 / vanilla | 104° → 0 / 0 | 106°/1401 → 0 / 15°/380 |
| `jump_idle_climb_fail` | 2.200 | 105°/132 | 69°/252 | 25°/298 → 0 / vanilla | 90° → 0 / 0 | 57°/787 → 0 / 25°/789 |

\* `jump_180`'s remaining "hips" motion is `Torso_Hips_SpineTarget_JNT`/`UpOffset`, not `Hips` (which is constant), plus an
animated `hipsUpOffset` float track (−0.4…7.8) kept from vanilla. In `legs`, leg-IK controls still move because they are
root-parented and follow the hips driver; relative to that driver the legs move ≤23 mm / 0.4° and the foot IK ≤10 mm.
`legs` = diagnostic split, hips keep the full vanilla jump bob (up to 189 mm).

## toggle

```
let evt = new AnimWrapperWeightSetter(); evt.key = n"cyberfall_wallrun"; evt.value = 1.0; player.QueueEvent(evt);  // on
evt.value = 0.0                                                                                                     // off
```

## test tomorrow (rig, camera pitched down, per docs/method.md)

The mod build carries four pose modes for this (Mod Settings `Body pose`, or `dev/harness/setpose.sh NAME`). All keep the
wall hand (position-only IK, as Glide) and release on every exit Glide uses (run end, kick, OnExit, OnForcedExit, ground
states, the Tick backstop, the delayed flush, a pose-mode change):

| setting | mode | what runs |
|---|---|---|
| `Clip` | 8 | wrapper `cyberfall_wallrun` = 1 from wall contact to release, no foot IK |
| `ClipLegs` | 9 | wrapper `cyberfall_wallrun_legs` = 1, no foot IK (hips keep the vanilla bob; separates hips from legs) |
| `ClipIK` | 10 | `cyberfall_wallrun` = 1 plus the skate foot IK (Glide's feet) |
| `ClipHold` | 11 | no wrapper; the graph's `slide` float held at 1 from jump entry (`JumpEvents.OnEnter`), refreshed every air frame, cleared on run end or any release; gives up after 1.0 s of flight with no run. Script-only comparison |

1. Build and install the mod as usual. Copy `CyberfallWallrunLegs.archive` (rebuild with `tools/make.sh`, not committed) and
   `.archive.xl` to `<game>/archive/pc/mod/`. Do **not** copy `WrapperToggle.reds.txt`. Launch; check the ArchiveXL log has no
   error for `CyberfallWallrunLegs`.
2. **Ground positive control:** run `dev/harness/stage.sh` once, stand V on open flat ground, then `dev/harness/clip-ground.sh`
   (and `dev/harness/clip-ground.sh cyberfall_wallrun_legs`). Both wrappers are cleared at entry and on any exit or interrupt;
   `dev/harness/wrapper-off.sh` is the manual one-shot clear. It sets the wrapper from Lua (no Cyberfall run involved), jogs and sprints looking
   down 70 degrees with the wrapper off and on, profiles every frame (`prof-ground.lua`) and records each. By hand instead:
   CET `Game.CfWallrunLegsWrapper(Game.GetPlayer(), true)` / `false`. Pass: with the wrapper on the legs hold a bent-knee stance
   and the hips don't bob (prof-sum hips_p2p, foot ranges far below "off"); arms and weapon sway as usual. If nothing changes,
   the set did not bind or lost on priority: try priority 100, and check whether the clips are cached until the next animset
   swap (`applyInertializationOnAnimSetSwap` is on these nodes). Walk (not jog) needs `CF_WALK_KEY` set to the rig's walk key.
3. Toggle mid-gait by hand while walking: does the swap apply at once, after a blend, or only on the next state entry?
4. **Wall A/B:** at the test wall, `./clip-test.sh` (default modes `Off Glide Clip ClipLegs ClipIK ClipHold`). Per mode: one
   profiled run at level pitch (`prof-<mode>.csv`, the same `place.sh 6 0.9 -12` + keystrokes as the 5 Dec profile loop), one
   recorded run at -70 degrees (`clip-<mode>.mp4`, also profiled as `prof-<mode>-p70.csv`), cfev logs, then a `prof-sum.py`
   table. Clip/ClipIK/ClipHold (and Glide, judged on the same thresholds) PASS with hips p2p < 0.03 m, each foot rel. hips range
   < 0.10 m and foot axis Z range < 0.5 (after the first 0.10 s); ClipLegs is judged on the foot ranges only (its hips bob by
   design); Off is BASE (0.144 m hips, see docs/pose.md). Under 0.8 s measured is SHORT: inconclusive, exit 3, not a FAIL.
   Events per run come from `cfev.sh` marker slices, not `drain.sh`. Repeat at least 3 times per mode, both wall sides
   (`place.sh` theta/side), per docs/method.md.
5. Check armed and unarmed, both body types, kick and forced exits. After each run `clip-test.sh` reads
   `Game.CfWallrunWrapperState` and warns (exit 4) unless both keys were last queued at 0, nothing is owned and no hold is up;
   `pose_leak` lines mean the Tick backstop had to clear something. Limit: that readback tracks what Cyberfall queued, not the
   engine's weight, so also walk on the ground afterwards and look. A pose-mode change mid-run ends that run's pose (mode 0,
   `"invalidated":true` in run_end) instead of re-arming the old mode; both keys are also zeroed on player attach, on the first
   locomotion frame of a session, and whenever the wallrun is disabled or the pose mode changes.
6. Anatomy: the held stance is fall_loop frame 0. The interior knee angle is 139/131° (male L/R) and 144/140° (female), so flexion
   is about 41/49° and 36/40°, inside the 0–135° gate on paper. Thighs are pitched about 20° forward. Measure the stance in game anyway.
7. Restore the saves (`restore-saves.sh`, game closed).

### jump checks (after the steps above, wrapper on by hand: CET `Game.CfWallrunLegsWrapper(Game.GetPlayer(), true)`)

- **Jump in place**, looking down 70°: graph picks `jump_idle` (in `jump` and `land`). Pass: legs stay in the fall_loop
  stance through takeoff and landing, arms as vanilla. Repeat with `cyberfall_wallrun_legs` (legs held, hips still dip).
- **Sprint-jump on flat ground**, looking down: `speed ≥5.41` selects `jump_sprint`. Pass: no leg stride in the air. If the
  in-place jump changes and this doesn't, speed was under 5.41 (→ `jump_0`, also swapped) or the set lost on priority.
- **Then the wallrun** (`./clip-test.sh`, modes `Off Clip ClipLegs`). Pass: foot axis rows flat, hip-relative foot range
  < 0.10 m; c1's Off trace had 0.6–0.8 m foot excursion and 0.144 m hips. Expect the hips bob to stay in `ClipLegs`.
- Wrapper off, repeat one sprint-jump: vanilla legs return.

### landing with the wrapper on: turn it off before landing

The jump clips carry the landing too, so holding fall_loop frame 0 for the whole clip removes it. Male `jump_sprint` tags
`landing` at frames 21–31 of 40; `jump_0/90/180/270` tag `fpp_land_main` 15–19 and `fpp_land_secondary` 20–30, which the
`Jump/land` SkPhaseAnim nodes play. In vanilla that span is the knee absorb and foot plant (`jump_sprint` hips drop 147/143 mm male/female over frames 21–28, both feet come
under the hips). Held, the legs stay in the airborne fall stance through touchdown, and in `hold` the hips don't drop either.
`land` → Ground then plays the (also swapped) Ground clips, so the stance persists while walking off. Special lands
(`landing_hard`/`_damaged`/`_to_crouch`) are not swapped and still animate. **Recommendation:** clear the wrapper on run release
or kick (as the `Clip*` modes already do), not on ground contact, so the ~0.1–0.15 s state blend into `land` already samples
vanilla clips. For the ground tests above, landing in the held stance is the expected (ugly) result and the point of the test.

Note: female `jump_sprint` carries **no** phase events at all, and male `jump_sprint` has only `jump_start`/`landing` (as
`animAnimEvent_Phase`), none of the `fpp_jump_up`/`fpp_land_main` phases the graph's nodes request. Every other jump clip has
them. What the engine does with a missing phase is not known offline. c1's trace covering 0.13–1.20 s of the 1.30 s clip is
consistent with the whole clip playing while `fpp_jump_up_end` never fires (the run stays in inner `jump`), but that is a hunch.

## not verified

The runtime has to show: priority ordering, when an in-flight Ground clip re-resolves after a wrapper change, whether the
graph is actually in Ground during a run (c1 says Jump with `jump_sprint`, now covered; a run that reaches inner `fall` would need
`fall_loop`/`jump_loop_*` replaced too), whether a swap applies to a clip already playing when the wrapper is set mid-air
(`applyInertializationOnAnimSetSwap` is on all jump nodes), how phase-less `jump_sprint` is timed, and how the
`hold` Spine re-solve looks skinned: Hips→Spine distance is constant in vanilla (103/86 mm) but ranges 23–199 mm (male) and 7–206 mm
(female) across the jump clips (Ground clips 46–146 mm). How the Maya rig and leg IK treat the
held IK controls, and fractional wrapper weights. Additive camera bob (`head_bobbing.anims`) is separate and unchanged.

## priority direction (5 Dec update)

ArchiveXL passes `priority` straight into `animAnimSetupEntry.priority` and pushes the entry onto `animations.gameplay`
(`src/App/Extensions/Animation/Extension.cpp`, `OnInitializeAnimations`); it does not interpret it. UTPP's author reports the
priority-199 security-cam set winning over the 200 locomotion set in game, and vanilla's own wrapper-gated variants sit at 128
under the 200 base, so lower wins and 127 is right. Evidence is a third party's observation (an AI-assisted repo), not ours.

## toggle precedent in vanilla (5 Dec)

Vanilla queues the same event on the player for vehicle passenger poses: `new AnimWrapperWeightSetter()` with `key` = the animset
override name and `value` = weight, then `passenger.QueueEvent(evt)` (decompile: `SetAnimsetOverrideForPassenger`, and the
`AnimationControllerComponent.SetAnimWrapperWeight` helper at ~57723 which does the same on any GameObject). So the toggle path
and target are the game's own; what is still unproven is that OUR set binds to the wrapper name on the player's root component.
