-- e2b-3.lua (f1 E2b, redscript writer 3): si.SetAnimationParameterFeature AFTER wrappedMethod in LocomotionEventsTransition.OnUpdate. Sets the dev flat Cyberfall.locoWriter live (needs cyberfall-harness.yaml with
-- the locoWriter keys installed: SetFlat on a missing flat is refused), zeroes the probe counters, returns flat readback + probe.
local ok = TweakDB:SetFlat('Cyberfall.locoWriter', 3)
local okR, rb = pcall(function() return Game.CfLocoWriterReset(Game.GetPlayer()) end)
return 'setflat=' .. tostring(ok) .. ' flat=' .. tostring(TweakDB:GetFlat('Cyberfall.locoWriter')) .. ' | ' .. (okR and tostring(rb) or ('no probe: ' .. tostring(rb)))
