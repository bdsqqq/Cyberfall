-- e2b-5.lua (f1 E2b, redscript writer 5): si.SetAnimationParameterFeature at the tail of LocomotionAirEvents.OnUpdate, Running() wallrun air frames only; E2B_FALL=true also sets the graph float `fall` = 1.
-- ARM script. Fails closed: errors (lua.sh exit 1) unless the dev flat Cyberfall.locoWriter reads back 5 AND
-- Game.CfLocoWriterArm accepted it (LocoProbe.reds). Scope is enforced game-side (wallrun; blocked frames are counted).
-- E2B_SECS (default 12, max 30): game-side deadline, so a lost shell cannot leave the writer on.
-- Disarm with e2b-0.lua (it also verifies by readback).
if not Game.GetPlayer() then error('no player') end
if TweakDB:GetFlat('Cyberfall.locoWriter') == nil then error('no Cyberfall.locoWriter flat (harness yaml not installed)') end
local ok = TweakDB:SetFlat('Cyberfall.locoWriter', 5)
local flat = TweakDB:GetFlat('Cyberfall.locoWriter')
if not ok or flat ~= 5 then error('setflat=5 failed: ok=' .. tostring(ok) .. ' flat=' .. tostring(flat)) end
local okA, st = pcall(function() return Game.CfLocoWriterArm(Game.GetPlayer(), 5, E2B_SECS or 12.0, E2B_FALL == true) end)
if not okA then pcall(function() TweakDB:SetFlat('Cyberfall.locoWriter', 0) end); error('no probe: ' .. tostring(st)) end
st = tostring(st)
if st:sub(1, 6) ~= 'armed ' then pcall(function() TweakDB:SetFlat('Cyberfall.locoWriter', 0) end); error('arm ' .. st) end
return st
