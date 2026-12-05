-- e2b-cet.lua (f1 E2b writers 1-2 of the plan: E5's CET route with the types fixed, optionally delayed). Runs as prof2.lua's
-- PF2_HOOK, so load prof2.lua FIRST. Set before loading (one lua.sh call: 'E2B_DELAY=0.02; E2B_INAIR="float"; <this file>'):
--   E2B_DELAY   ApplyFeature delay argument, s (nil/0 = none; plan: 0.001 and 0.02)
--   E2B_INAIR   nil (leave inAir alone, the plan's E2b), "float" (f.inAir = 1.0), "bool" (f.inAir = true, E5's line)
--   E2B_SPEED   speed to write (default 6.0); E2B_VZ: also SetVerticalSpeed(E2B_VZ) when set
-- Counts: E2B_N writes done; a throwing write is counted in PF_ERR / PF_ERR1 by prof2's hook pcall (prof-get.sh prints it).
E2B_N = 0
local A, P, key = AnimationControllerComponent, Game.GetPlayer(), CName.new('playerLocomotion')
PF2_HOOK = function()
  local f = NewObject('AnimFeature_PlayerMovement')
  f.speed = E2B_SPEED or 6.0
  if E2B_VZ then f:SetVerticalSpeed(E2B_VZ) end
  if E2B_INAIR == 'float' then f.inAir = 1.0 elseif E2B_INAIR == 'bool' then f.inAir = true end
  if E2B_DELAY and E2B_DELAY > 0 then A.ApplyFeature(P, key, f, E2B_DELAY) else A.ApplyFeature(P, key, f) end
  E2B_N = E2B_N + 1
end
return 'cet writer on delay=' .. tostring(E2B_DELAY) .. ' inAir=' .. tostring(E2B_INAIR)
