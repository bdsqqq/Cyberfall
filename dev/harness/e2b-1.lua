-- e2b-1.lua (f1 E2b, redscript writer 1): ApplyFeature (queued entity event) after every locomotion frame. Sets the dev flat Cyberfall.locoWriter live (needs cyberfall-harness.yaml with
-- the locoWriter keys installed: SetFlat on a missing flat is refused), zeroes the probe counters, returns flat readback + probe.
local ok = TweakDB:SetFlat('Cyberfall.locoWriter', 1)
local okR, rb = pcall(function() return Game.CfLocoWriterReset(Game.GetPlayer()) end)
return 'setflat=' .. tostring(ok) .. ' flat=' .. tostring(TweakDB:GetFlat('Cyberfall.locoWriter')) .. ' | ' .. (okR and tostring(rb) or ('no probe: ' .. tostring(rb)))
