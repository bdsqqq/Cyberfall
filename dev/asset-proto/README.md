# asset-proto: wallrun legs via a gated animset (dev only, not shipped)

Built offline 5 Dec; **nothing here has run in game**. A new ArchiveXL animset swaps the Ground first-person gait clips
for a still lower body while a wrapper is set. The point is to stop the walk cycle under V during a run without editing the graph.

## what is in it

- `archive/pc/mod/CyberfallWallrunLegs.archive` contains 4 animsets in `cyberfall\animations\`. Each one holds the 27 clips
  the Ground FPP state machine samples: `fpp_walk_slow_{0,045,…,315}`, `fpp_walk_fast_*`, `fpp_jog_*` and
  `fpp_sprint_{0,left,right}` (`derived/graph/player_locomotion.sm_clips.txt`, SM #55). Names, durations, frame
  counts, foot events and float tracks are the vanilla ones (`base\animations\player\{male,female}\body\player_locomotion.anims`,
  basegame_1_engine), as are all arm, hand, spine, head and camera keys. Only the lower body is replaced, by frame 0 of
  `fall_loop` (`player_exploration.anims`, same rig, matching body type).
  - `cf_wallrun_hold_{ma,wa}`: legs, leg-IK controls (`leg_*_ik`, `Torso_*Leg_*`) and hips are constant. `Spine` and
    `Torso_Hips_Offset_JNT` are re-solved so the upper body and the rig's hips driver match vanilla in model space (offline:
    ≤0.43 mm / 0.04° on arms, hands and head; hips driver = held `Hips` to ≤0.9 mm).
  - `cf_wallrun_legs_{ma,wa}`: legs and leg-IK controls are fixed relative to the vanilla hips driver. The hips keep their bob, and the upper body is identical to vanilla. Use this one as a diagnostic.
- `archive/pc/mod/CyberfallWallrunLegs.archive.xl`: `animations:` entries on `root` of `player_{ma,wa}_fpp.ent` and the
  `_ep1` entities, priority 127 (vanilla locomotion is 200, variant sets 128), gated by `vars: [cyberfall_wallrun]` or
  `[cyberfall_wallrun_legs]`.
- `WrapperToggle.reds`: sets or clears the wrapper (`AnimWrapperWeightSetter`, as in UTPP `utpp_body.reds` L46–61). It is
  **not** wired in, and the comments list the call sites (`Wallrun.reds` BeginRun, `Pose.reds` Release).
- `tools/`: rebuild with `tools/make.sh <scratch> dev/asset-proto` (needs `/tmp/cyberfall-anim-data/json` and the
  wk.sh WolvenKit 9.1 setup). The script decodes, edits and re-encodes `animAnimationBufferCompressed`, re-converts the files with WolvenKit, packs them, unpacks them and compares the result.

## toggle

```
let evt = new AnimWrapperWeightSetter(); evt.key = n"cyberfall_wallrun"; evt.value = 1.0; player.QueueEvent(evt);  // on
evt.value = 0.0                                                                                                     // off
```

## test tomorrow (rig, camera pitched down, per docs/method.md)

1. Copy the `.archive` and `.archive.xl` to `<game>/archive/pc/mod/`. Copy `WrapperToggle.reds` to `r6/scripts/Cyberfall/`. Launch the game
   and check that the ArchiveXL log shows no error for `CyberfallWallrunLegs`.
2. **Positive control on the ground, wrapper on by hand:** CET `Game.CfWallrunLegsWrapper(Game.GetPlayer(), true)`, then
   walk, jog and sprint and look down. Pass: legs hold a bent-knee stance, the hips don't bob, arms and weapon sway as usual.
   Wrapper off: vanilla gait returns. If nothing changes, the set did not bind or lost on priority. Try priority 100, and check
   that the clips aren't cached until the next animset swap (`applyInertializationOnAnimSetSwap` is on these nodes).
3. Toggle mid-gait, while walking: does the swap apply at once, after a blend, or only on the next state entry?
4. Wire it in (BeginRun on, Release off), Pose mode A/off, run more than 0.8 s, profile with `dev/harness/prof-run.lua`.
   Pass: hips height bob well under the 0.144 m baseline, foot axis rows flat. Repeat with `cyberfall_wallrun_legs`
   to separate the hips from the legs.
5. Check armed and unarmed, both wall sides, both body types, kick and forced exits. Confirm the wrapper is back at 0
   (walk on the ground afterwards).
6. Anatomy: the held stance is fall_loop frame 0. The interior knee angle is 139/131° (male L/R) and 144/140° (female), so flexion
   is about 41/49° and 36/40°, inside the 0–135° gate on paper. Thighs are pitched about 20° forward. Measure the stance in game anyway.

## not verified

The runtime has to show: priority ordering, when an in-flight Ground clip re-resolves after a wrapper change, whether the
graph is actually in Ground during a run (a Jump/fall run would need `fall_loop`/`jump_loop_*` replaced too), how the Maya rig and leg IK treat the
held IK controls, and fractional wrapper weights. Additive camera bob (`head_bobbing.anims`) is separate and unchanged.

## priority direction (5 Dec update)

ArchiveXL passes `priority` straight into `animAnimSetupEntry.priority` and pushes the entry onto `animations.gameplay`
(`src/App/Extensions/Animation/Extension.cpp`, `OnInitializeAnimations`); it does not interpret it. UTPP's author reports the
priority-199 security-cam set winning over the 200 locomotion set in game, and vanilla's own wrapper-gated variants sit at 128
under the 200 base, so lower wins and 127 is right. Evidence is a third party's observation (an AI-assisted repo), not ours.
