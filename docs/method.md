# how we check poses and animation

Read before planning, building or judging anything that moves a limb. Written after a bad palm pose (a wrist bent past its
limit) was picked by eye and a vision judge called it "awkward, can't call it impossible".

## 1. anatomy gate (before anything is recorded or shown)

A pose that breaks these is rejected, whatever it looks like in a still. Degrees, adult human, from neutral.

| joint | limits |
|---|---|
| elbow | flexion 0 to 145, never hyperextends |
| forearm roll | pronation/supination about 90 each way from neutral (thumb up). 180 total is not available at the forearm |
| wrist | flexion 80, extension 70, radial deviation 20, ulnar deviation 30 |
| shoulder | flexion 180, extension 60, abduction 180, internal rotation 70, external rotation 90 |
| knee | flexion 0 to 135, bends one way only (shin goes backward), no sideways bend, no hyperextension |
| hip | flexion 120, extension 20, abduction 45, adduction 30, rotation 45 each way |
| ankle | dorsiflexion 20, plantarflexion 50, inversion 35, eversion 15 |

Rules of thumb: a loaded knee points the way the toes point (within about 15 degrees); a hand on a wall beside you has
the fingers up or forward and the forearm pointing at the wall, not along the run with the palm turned out; if a target
needs two limits at once (wrist and forearm roll, say), count the sum.

## 2. measure, do not eyeball

Read joint points from the game, compute the angles, and fail the pose when one leaves its range. The player's slot
components expose transforms (`slots`: `left_foot`, `right_foot`, `hips`; `ItemAttachmentSlots`: `Spine3`, `RightArm`,
`RightHand`, `LeftArm`, `LeftHand`, `Head`; `GetSlotTransform(name)` takes one argument in CET Lua). The measurement script
is not written yet (planned: dev/harness/anatomy.lua).

## 3. vision judges

Use them for what pixels show (is a leg visible, did something pop, is the hand near the wall), never as the anatomy check.
Every judge brief carries section 1, and the judge must say "plausible", "implausible" or "cannot tell" for each limb it
can see. "Cannot tell" counts as a fail for anatomy. A judge that only compares pictures cannot tell a bent-past-limit
wrist from a stylish one.

## 4. experiments

One change at a time; a positive control first; record null results; discard any clip whose run is under 0.8 s (the first
run after a launch is often a 0.13 s fluke); restore the saves after every game session.

## 5. do not repeat (all failed in game, judged from frames)

HoverJumpData (briefly tucks, walk returns), Scene.tier 3, playerLocomotion override, IK priority 200 or -1000, a sink
(-3 and -12 m/s2), foot orientation weight 1, hiding the leg meshes (works, but the player does not want it), palm
orientation toward the wall (breaks the wrist). Details: docs/pose.md.
