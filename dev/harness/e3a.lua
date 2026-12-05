-- e3a.lua (f1 E3a): turn on the vanilla sickLocomotion anim wrapper (player_locomotion_sick.anims, priority 128, same-name
-- fpp_idle_stand / fpp_walk_slow_0 beside the base set) mid-stride and flag the frame for prof2 (mark column). Load prof2.lua
-- first and be walking slowly. Set before loading (one lua.sh call):
--   E3A_VALUE  1.0 (default) on, 0.0 off (clears the mark too)
--   E3A_SHAM   true: set the mark ONLY, queue no event (the sham trial prof2-sum.py --judge switch --sham compares against)
-- Raw event: CfWallrunWrapperState does not see it, so run-f1.sh's cleanup clears this key itself. Errors (lua.sh exit 1)
-- when there is no player or prof2 is not loaded, so the runner never scores a trial whose switch did not happen.
-- Caveat (plan): the wrapper also drives an upper-body override; judge the legs from the numbers only. The mark is when CET
-- QUEUED the event, not when the graph applied it.
local p = Game.GetPlayer(); if not p then error('no player') end
if not PF2_COLS then error('prof2.lua not loaded') end
local v = E3A_VALUE or 1.0
if E3A_SHAM and v > 0 then PF2_MARK = true; return 'sham mark=true (no event)' end
local e = NewObject('AnimWrapperWeightSetter'); e.key = CName.new('sickLocomotion'); e.value = v
p:QueueEvent(e)
PF2_MARK = v > 0
return 'sickLocomotion=' .. tostring(e.value) .. ' mark=' .. tostring(PF2_MARK)
