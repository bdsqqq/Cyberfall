-- e2b-4.lua (f1 E2b, redscript writer 4): si.SetAnimationParameterFeature from a DelaySystem next-frame callback, re-armed every locomotion frame.
-- ARM script. Fails closed: errors (lua.sh exit 1) unless the dev flat Cyberfall.locoWriter reads back 4 AND
-- Game.CfLocoWriterArm accepted it (LocoProbe.reds). Scope is enforced game-side (standing; blocked frames are counted).
-- E2B_SECS (default 6, max 30): game-side deadline, so a lost shell cannot leave the writer on.
-- Disarm with e2b-0.lua (it also verifies by readback).
if not Game.GetPlayer() then error('no player') end
if TweakDB:GetFlat('Cyberfall.locoWriter') == nil then error('no Cyberfall.locoWriter flat (harness yaml not installed)') end
local ok = TweakDB:SetFlat('Cyberfall.locoWriter', 4)
local flat = TweakDB:GetFlat('Cyberfall.locoWriter')
if not ok or flat ~= 4 then error('setflat=4 failed: ok=' .. tostring(ok) .. ' flat=' .. tostring(flat)) end
local okA, st = pcall(function() return Game.CfLocoWriterArm(Game.GetPlayer(), 4, E2B_SECS or 6.0, false) end)
if not okA then pcall(function() TweakDB:SetFlat('Cyberfall.locoWriter', 0) end); error('no probe: ' .. tostring(st)) end
st = tostring(st)
if st:sub(1, 6) ~= 'armed ' then pcall(function() TweakDB:SetFlat('Cyberfall.locoWriter', 0) end); error('arm ' .. st) end
return st
