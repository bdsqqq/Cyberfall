-- e2b-cet.lua (f1 E2b writers 1-2 of the plan: E5's CET route with the types fixed, optionally delayed). Runs as prof2.lua's
-- PF2_HOOK, so load prof2.lua FIRST (errors otherwise). Set before loading (one lua.sh call: 'E2B_DELAY=0.02; <this file>'):
--   E2B_DELAY   ApplyFeature delay argument, s (nil/0 = none; plan: 0.001 and 0.02)
--   E2B_INAIR   nil (leave inAir alone, the plan's E2b), "float"/"bool": DIAGNOSTIC Codeware field coercion (see e2a.lua)
--   E2B_SPEED   speed to write via the native SetSpeed (default 6.0, parity with LocoProbe.reds); E2B_VZ: SetVerticalSpeed
--   E2B_SECS    deadline, s (default 6): the hook clears itself after it, so a lost shell cannot leave it writing
-- Counts: E2B_N writes submitted (queued, not graph readback); E2B_SKIP frames skipped as not standing (on ground, < 0.5 m/s:
-- CET has no locomotion state, so this uses the player's velocity). A throwing write counts in prof2's PF2_ERR_H.
-- Stop: 'PF2_HOOK=nil' (run-f1.sh checks E2B_N and that PF2_HOOK is nil afterwards).
if not PF2_COLS then error('prof2.lua not loaded') end
local P = Game.GetPlayer(); if not P then error('no player') end
E2B_N = 0; E2B_SKIP = 0
local A, key = AnimationControllerComponent, CName.new('playerLocomotion')
local speed, delay, vz, inair = E2B_SPEED or 6.0, E2B_DELAY, E2B_VZ, E2B_INAIR
local left = E2B_SECS or 6.0
PF2_HOOK = function(dt)
  left = left - dt
  if left <= 0 then PF2_HOOK = nil; return end
  local v = P:GetVelocity()
  if v.x * v.x + v.y * v.y > 0.25 then E2B_SKIP = E2B_SKIP + 1; return end
  local f = NewObject('AnimFeature_PlayerMovement')
  f:SetSpeed(speed)
  if vz then f:SetVerticalSpeed(vz) end
  if inair == 'float' then f.inAir = 1.0 elseif inair == 'bool' then f.inAir = true end
  if delay and delay > 0 then A.ApplyFeature(P, key, f, delay) else A.ApplyFeature(P, key, f) end
  E2B_N = E2B_N + 1
end
return 'cet writer on delay=' .. tostring(delay) .. ' inAir=' .. tostring(inair) .. ' secs=' .. tostring(left)
