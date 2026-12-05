# thr: the AirThrusters-trap animset (f1 H1, dev only, not shipped)

Built offline 5 Dec in a copy of `dev/asset-proto` (`/tmp/cf-research/f2b/asset-proto-thr`); the repo is untouched. **Nothing here
has run in game.** It adds a third gated set next to `CyberfallWallrunLegs`: the three clips the graph's `AirThrusters` state plays,
with the lower body held at `fall_loop` frame 0 and the upper body left as vanilla authored it.

`V:` = `/tmp/mods-build-wGhUap/decomp/vanilla.reds`; `LS:` = `/tmp/cyberfall-anim-data/derived/graph/player_locomotion.statemachines.txt`;
`L:` = `…/player_locomotion.tree.slim.txt`.

## bottom line

- `archive/pc/mod/CyberfallThrusterLegs.archive` (114 KB) + `.archive.xl`: `cf_thr_ma.anims` / `cf_thr_wa.anims`, 3 clips each,
  `vars: [cyberfall_thr]`, priority 127, `root` of the same four player entities. Pack → unpack → re-read is byte-identical, and every
  channel the build doesn't touch is byte-equal to vanilla (`tools/verify_thr.py`).
- The default build is a **hard hold from frame 0** (no ease). An ease-in build (`make-thr.sh … 0.2`) exists as an alternate archive,
  but it re-introduces leg motion on entry, so it isn't the default. See "ease-in" below.
- The graph state has **no exit a wallrun could trip by accident** beyond the any-state events vanilla sends for jump, dodge,
  ground slam, status effect, death, swim and ladder. The only way to Ground is `StandEnter`, which vanilla pushes on every touchdown
  into `stand`. `Fall` and `state → 0` park the inner machine in `thrusters_end` and never leave the state.
- `player_base` never reads `AirThrusterData` or `HoverJumpData`, and no thruster clip name appears in any other extracted animgraph
  (verified, below). The arms are not switched to a different layer. They play whatever the body clip authors, under the same
  `player_base` arm and weapon IK as every other locomotion clip.

## what is in it

| | |
|---|---|
| source clips | `thrusters_start` (0.833 s, 26 frames), `thrusters_loop` (3.033 s, 92 frames), `thrusters_end` (1.533 s, 47 frames) from `base\animations\player\{male,female}\body\player_exploration.anims` (basegame_1_engine; manifest SHA-256 OK). Same names, durations and frame counts in both bodies. The extracted body sets hold no other copy, and the local `basegame_4_animation.archive` holds none either (only `q115_jet_thrusters_boots_equip.anims`, a quest set). |
| graph use | `AirThrusters` SM #2891 (L:2905–2917): Startup `thrusters_start` (fires loop event `thruster_startup_end`) → Loop `thrusters_loop` (looped) → Recovery `thrusters_end` (no loop event, no exits). `HoverJump` SM #3248 samples the same three names. |
| held | `LEGS` (10), `LEGIK` (11) and `Hips` = `fall_loop` frame 0 of the matching body type. `Torso_Hips_Offset_JNT` and `Spine` are re-solved per key time so the hips driver equals the held Hips and the upper body equals vanilla in model space. Root-space members follow `Torso_COG_Control_JNT` (the `hold` variant, unchanged code). |
| vanilla, byte-equal | every other channel (arms, hands, arm-IK controls, spine/chest, neck/head, camera, root), all float tracks (anim and const), events, motion extraction, `animationType`. |
| events kept | male `thrusters_start`: `FoleyAction mvs`@1, `FallStartTime`@9, `LandStartTime`@10, `JumpID`@11, `EFP_Left_Up`@17, `FallLoopEvent`@21, `LandToLocomotionEvent`@38. male `thrusters_loop`: `EFP_Right_Forward`@6, `LandToLocomotionEvent`@13. `thrusters_end`: none (null events handle). female: only `FoleyAction mvs`@1 on start. `thruster_startup_end` is not a clip event. It is the SkAnim node's own `animLoopEventName`, fired at clip end. |
| `.archive.xl` | `cyberfall_thr` → `cyberfall\animations\cf_thr_{ma,wa}.anims`, priority 127 (vanilla exploration set is 200, no vars). |

### what each clip animates (max rotation / max translation from frame 0, local channels; male, `bonetable.py`)

vanilla → thr (hard hold). female within a few degrees and mm (`/tmp/cf-research/f2b/bonetable-*-thr-*.txt`).

| clip | arms | hands | arm-IK ctrl | camera bone | hips | legs | leg-IK ctrl |
|---|---|---|---|---|---|---|---|
| `thrusters_start` | 128°/6 mm | 61° | 128°/835 mm | 109 mm | 32°/152 mm → 38°/111 mm\* | 111° → **0** | 54°/1176 mm → 0°/111 mm\* |
| `thrusters_loop` | 25°/1 | 24° | 20°/164 | 5 | 3.5°/41 → 3.4°/41\* | 34° → **0** | 36°/540 → 0°/22\* |
| `thrusters_end` | 91°/1 | 62° | 153°/890 | 134 | 23°/306 → 23°/125\* | 54° → **0** | 44°/630 → 0°/82\* |

\* What still moves under "hips" is `Torso_Hips_Offset_JNT` / `Torso_Hips_Control_GRP` (the driver chain, re-solved so the upper body
stays vanilla), and the rigid COG translation of the held set. Held `Hips` and the legs move **0°** in model space, and the whole held
lower body translates rigidly with the COG: 111 / 15–20 / 78 mm (start / loop / end, `verify-thr-ease0.txt`). This is the same mechanism
as `jump_90`'s 305 mm in the wallrun hold set. Leg-joint positions relative to Hips are constant.

### upper body vs vanilla (re-read set, raw-hierarchy FK, 31 samples)

≤0.40 mm / 0.06° arms, ≤0.38 mm hands, ≤0.71 mm arm-IK, ≤0.26 mm spine, ≤0.44 mm head, camera 0.00. Untouched channels byte-equal (both bodies, all clips).

## ease-in (option, not default)

`tools/make-thr.sh <scratch> <dest> 0.2` blends the held channels from vanilla `thrusters_start` to the held pose over the first 0.2 s
(smoothstep, one key per frame). It works as specified: leg joints at t=0 match vanilla (0 mm). **But it does not help the snap the f1 plan
worries about.** The snap happens when the graph switches from the incoming clip (jump/gait) to `thrusters_start` at 0 s blend
(LS:7), and vanilla `thrusters_start` frame 0 is no closer to the incoming legs than `fall_loop` frame 0 is. Leg joints relative to
hips, mean over the incoming clip (`/tmp/cf-research/f2b/analyze2.txt`):

| incoming | → thr_start f0 (ease target) | → fall_loop f0 (hard hold) |
|---|---:|---:|
| male `jump_sprint` | 795 mm | 773 mm |
| male `fpp_sprint_0` | 700 | 704 |
| female `jump_sprint` | 731 | 761 |
| female `fpp_sprint_0` | 643 | 744 |

So the ease swaps a ~0.7 m snap for a ~0.7 m snap followed by 0.2 s of extra leg travel (path 325 mm male, 438 mm female, against 0 for
the hard hold; `snap.txt`). Vanilla `thrusters_start` itself is not a smooth start either: legs travel 1.8–2.1 m of joint path in
0.83 s, with up to 157 / 244 mm per frame. A real fix for the entry snap is outside an animset. Options: the engine's inertialization on
state change (if it applies to 0 s any-state transitions; unknown offline), entering on a frame where the incoming legs are near the
held stance, or authoring a start clip that eases from a captured runtime pose (not possible from static data).
Alternate archive: `/tmp/cf-research/f2b/alt-ease0.2/archive/pc/mod/CyberfallThrusterLegs.archive` (same file name, same `.archive.xl`).

## graph facts (for the test design)

### AirThrusters transitions (LS:2–14, 79–80, 416–424)

| from | to | condition | blend | can it fire during a wallrun? |
|---|---|---|---|---|
| ANY | **AirThrusters** | `AirThrusterData.state` edge to 1 | 0 s, prio 0 | only if we write it, or vanilla `AirThrustersEvents.OnEnter` runs (needs stat `HasAirThrusters`, V:556229) |
| AirThrusters | Ground | event `StandEnter` | 0.20 s | vanilla pushes it in `StandEvents.OnEnter` (V:551633) on touchdown into stand. **Not** during a wallrun unless the PSM enters `stand` |
| ANY | Jump | event `Jump` / `DoubleJump` / `ChargeJump` | 0.16 / 0 / 0.20, prio 100 | **yes**: the Cyberfall kick pushes `DoubleJump` (Pose.reds:701), and vanilla Jump / DoubleJump / ChargeJump / CoolExitJump `OnEnter` push them |
| ANY | Dodge | event `Dodge` | 0.20 | yes if the player air-dodges (`DodgeAirEvents`, V:556976) |
| ANY | SuperHeroLandAction | event `GroundSlam` / `AirHover` | 0.10, prio 10 | yes if the player ground-slams (V:556411, 557159) |
| ANY | StatusEffect / Death / Swimming / Ladder / HoverJump / tpp_securitycam | feature edges | 0–0.3 | only on those gameplay events (stagger/knockdown, death, water, ladder, our own hover write, security cam) |
| inner Startup | Loop | AnimEnd `thruster_startup_end` | 0 | yes, after 0.833 s (with our set: the held pose continues, no visible change) |
| inner Startup / Loop | Recovery | event `Fall` | 0 | **yes**: vanilla `FallEvents.OnEnter` pushes `Fall` (V:284539) when the PSM goes jump → fall. Stays inside AirThrusters. With our set the legs stay held (`thrusters_end` is held too), but the upper body plays vanilla `thrusters_end` once (1.53 s, arms swing down, camera bone moves 134 mm) and then freezes on its last frame |
| inner Startup / Loop | Recovery | `AirThrusterData.state` edge to 0 | 0 | only if written |

No transition reads speed, verticalSpeed, `inAir`, `Land` or any float variable, so the native movement feature cannot pull V out.
`Land` is not an exit (unlike HoverJump, LS:89). After `StandEnter`, Ground → Jump needs `Fall` (with no locomotion wrapper set, LS:19)
or `verticalSpeed < -5` with `inAirState` (LS:23). The Jump machine enters `fall` directly on `StraightToFall` (LS:245).

### arms

- The body clips are not masked. `AirThrusters` is a plain full-body SkAnim output like Ground and Jump. Weapon and hand IK live in
  `player_base` (REPORT §2), and that graph has no input for this feature, so nothing about weapon IK changes on entry. Hand world-space
  blending is driven by the clip float tracks `leftHandWorldSpace` / `rightHandWorldSpace` (read by `MultipleParentConstraint`s in
  `player_base`, tree.slim L:3525–3533). They are **0 in all three thruster clips**, the same as `jump_sprint`, `fpp_sprint_0` and
  `fall_loop`. `allowFeetIk` / `enableLeft/RightFootIk` are const 0 (as in `jump_sprint`) and read by neither graph.
- What the arms show (unarmed, raw FK, hands minus camera bone, male): `thrusters_start` swings both hands from low and behind (z −0.67
  to −0.72 m, y −0.22) up to a raised guard in front (L (−0.19, +0.13, −0.35), R (+0.17, +0.05, −0.25)), 128° forearm motion and 0.4–0.5 m
  hand travel relative to the chest. `thrusters_loop` holds that guard with small drift: 25° max, hand range ≤113 mm. `thrusters_end`
  drops both hands to the sides (91°, 0.44–0.58 m). Compare `fall_loop`, which has the left hand out at shoulder height (−0.60, −0.56, −0.19).
  With a weapon, the arm-IK targets presumably come from the weapon layers as for every other body clip. That is unverified, so
  check armed in game.
- The camera bone moves in start (109 mm) and end (134 mm), 5 mm in the loop (bonetable). The fpp camera is bound to
  `Torso_fppCamera_Aim_JNT` (REPORT bottom line, item 5), so entry shows a camera dip unless that's masked elsewhere. This is unchanged by the set
  (camera kept vanilla, as specified).

### coupling to player_base (verified)

Counted string hits in every extracted animgraph (raw cr2w and WolvenKit json): `AirThrusterData`, `HoverJumpData` and `thrusters_` appear
**only** in `player_locomotion.animgraph`. `player_base`, `player_dualwield` (live ranged), `player_carrying`, `player_melee`,
`player_felled` and the rest have 0. REPORT bottom line item 5 ("`player_base.animgraph` that does not read `HoverJumpData` or `AirThrusterData`") holds for this extraction.
Caveat: `player_base` still evaluates its own locomotion additive (head bob) from `playerLocomotion.speed`, so the camera bob keeps running
while the legs are held.

## in-game test

Install: `CyberfallThrusterLegs.archive` + `.archive.xl` into `<game>/archive/pc/mod/`; check the ArchiveXL log has no error for it.
Optional, for the CET helpers: copy `/tmp/cf-research/f2b/Thruster.reds.txt` to `r6/scripts/Cyberfall/Thruster.reds` (not committed).
Measurement per f1 plan H0 (`prof2.lua`, or `prof-ground.lua` until prof2 exists). Pass thresholds below are f1's.

### E1a: script-only probe (no Cyberfall run, flat ground, ≤10 min)

The vanilla entry path is `AirThrustersEvents.SendAnimFeatureDataToGraph` → `scriptInterface.SetAnimationParameterFeature(n"AirThrusterData",
AnimFeature_AirThrusterData{state})`, with 1 on PSM enter and 0 on exit (V:556296–556356). The vanilla exit is `StandEvents.OnEnter` →
`PushAnimationEvent(n"StandEnter")` (V:551633). From outside a PSM state we use the queued equivalents (`ApplyFeature` / `PushEvent`,
V:57605 / 57636).

1. Stand still, camera pitched −70°, profiler on.
2. **Control, stock clips** (wrapper off): `./feat.sh AnimFeature_AirThrusterData state 0 AirThrusterData`, then
   `./feat.sh AnimFeature_AirThrusterData state 1 AirThrusterData` (or `Game.CfThrusterEnterOpt(Game.GetPlayer(), false)`).
   Expected: the thruster tuck plays (legs lift, hands come up to a guard) and then loops. Wait 1.0 s, hold W+LSHIFT 3 s.
   Pass (state entered and trapped): foot−hips z range ≤ 0.15 m per foot over the last 2 s of sprinting (vanilla sprint ≥ 0.40).
   Exit: `./ev.sh StandEnter` (or `Game.CfThrusterExit(Game.GetPlayer())`). Gait should return within 0.3 s. If the Lua event does
   nothing, jump once (any-state `Jump`) and land, which makes vanilla push `StandEnter`. Then `./feat.sh … state 0 …` to re-arm the edge.
3. **Held legs**: `./lua.sh "local e=NewObject('AnimWrapperWeightSetter'); e.key=CName.new('cyberfall_thr'); e.value=1.0; Game.GetPlayer():QueueEvent(e); return 'on'"`
   (or `Game.CfThrWrapper(Game.GetPlayer(), true)`), then the same state 0 → 1 and sprint. Pass: same foot criterion, plus the
   legs show the fall_loop stance (no tuck: knee interior ~131–144°, thighs ~20° forward), the hands still do the thruster guard, and
   hipsRel p2p ≤ 0.03 m once the loop runs (the held set moves the held lower body rigidly ≤20 mm in the loop).
   Also toggle the wrapper off and on while trapped: does the swap apply mid-clip (inertialization on swap), or only on the next state entry?
4. Exit as in 2, then wrapper off. Walk: vanilla gait, no `pose_leak`.
5. Failure readouts: state never entered → write state 0 in one `lua.sh` call and 1 in the next (the edge may need a sampled 0);
   then try the PSM-side write (`CfThrusterEnterSi` from a wrap). Entered, but gait comes back while sprinting → log which vanilla event fired.
   `StandEnter` from a stand re-entry on sprint start is possible (StandEvents runs on entering stand), so H1 can still hold in the air: go to E1b.

### E1b: wallrun (needs the mod patch from f1 prep item 4)

At run start: `CfThrusterEnterSi(scriptInterface)` (wrapper on, state 0 → 1). On release (run end, kick, OnExit, forced exit,
Tick backstop): `CfThrusterExitSi(scriptInterface, !onGround)`, which pushes `StandEnter`, sets state 0 and clears the wrapper, and if still
airborne pushes `Fall` + `StraightToFall` on the next frame (so Ground → Jump → `fall`). Run ≥1.5 s; Pose Off vs this vs Glide.
Pass: f1's four criteria, no one-frame foot jump > 0.25 m at entry, and gait back ≤0.4 s after landing.
Watch for: the vanilla `Fall` event moving the inner machine to `thrusters_end` (upper body plays the 1.5 s drop, then freezes). If
seen, either suppress it by entering after jump → fall, or re-send the 0 → 1 edge (restarts `thrusters_start`).

## rebuild

`tools/make-thr.sh <scratch> <dest> [ease_s]` (default 0). It runs `build.py <json> <out> thr <ease>`, WolvenKit convert/pack, list,
extract, convert back, then `reread_check.py … cf_thr_ma cf_thr_wa`. After it: `python3 -I tools/verify_thr.py tools <json_root>
<scratch>/thr-*/reread/cyberfall/animations <ease>`. The wallrun build (`make.sh`, `build.py` with two args) is unchanged: its four json sets are identical to the b4 build (`/tmp/cf-research/b4/run-1796446614/json`), checked 5 Dec.
The edits to `build.py` add the `thr` plan and the `ease` path, and the `hold` code is shared. `reread_check.py` now takes set stems and
tolerates clips with no events.

## not verified

Everything runtime: that ArchiveXL binds the set and 127 beats the 200 exploration set, that `ApplyFeature` from CET produces an edge the
graph sees, wrapper timing against inertialization, whether `StandEnter` from Lua reaches the graph, the camera dip on entry, the armed
upper body, and how the 0 s any-state switch looks skinned. Note that `HoverJump` uses the same clips: while `cyberfall_thr` is set, the mod's
existing `Hover` pose mode would also show held legs.
