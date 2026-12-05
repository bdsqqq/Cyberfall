-- e3a.lua (f1 E3a): turn on the vanilla sickLocomotion anim wrapper (player_locomotion_sick.anims, priority 128, same-name
-- fpp_idle_stand / fpp_walk_slow_0 beside the base set) mid-stride and flag the frame for prof2 (mark column). Load prof2.lua
-- first and be walking slowly. Pass E3A_VALUE (default 1.0); 0.0 turns it back off. Raw event: CfWallrunWrapperState does
-- not see it, so run-f1.sh's cleanup clears this key itself. Caveat (plan): the wrapper also drives an upper-body override;
-- judge the legs from the numbers only.
local e = NewObject('AnimWrapperWeightSetter'); e.key = CName.new('sickLocomotion'); e.value = E3A_VALUE or 1.0
Game.GetPlayer():QueueEvent(e)
PF2_MARK = (E3A_VALUE or 1.0) > 0
return 'sickLocomotion=' .. tostring(e.value) .. ' mark=' .. tostring(PF2_MARK)
