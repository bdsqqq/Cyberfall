-- e2b-0.lua (f1 E2b, writer 0): DISARM and verify. Sets the dev flat Cyberfall.locoWriter to 0 and locoSetVz to false, calls
-- Game.CfLocoWriterDisarm (bumps the probe generation: an outstanding writer-4 callback is void; queues one neutral
-- playerLocomotion write and `fall` = 0 if writer 5 set it, on the next locomotion frame). Errors (lua.sh exit 1) unless the
-- flat reads back 0 and the probe reports armed=0. Works without the probe (older build): then only the flat is checked.
if not Game.GetPlayer() then error('no player') end
if TweakDB:GetFlat('Cyberfall.locoWriter') == nil then return 'no flat (harness yaml not installed): nothing to disarm' end
local ok = TweakDB:SetFlat('Cyberfall.locoWriter', 0)
pcall(function() TweakDB:SetFlat('Cyberfall.locoSetVz', false) end)
local flat = TweakDB:GetFlat('Cyberfall.locoWriter')
local vz = TweakDB:GetFlat('Cyberfall.locoSetVz')
if not ok or flat ~= 0 then error('setflat=0 failed: ok=' .. tostring(ok) .. ' flat=' .. tostring(flat)) end
if vz == true then error('locoSetVz still true') end
local okD, st = pcall(function() return Game.CfLocoWriterDisarm(Game.GetPlayer()) end)
if not okD then return 'flat=0 (no probe in this build: ' .. tostring(st) .. ')' end
st = tostring(st)
if not st:find(' armed=0 ', 1, true) then error('probe still armed: ' .. st) end
return 'disarmed ' .. st
