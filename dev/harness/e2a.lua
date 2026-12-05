-- e2a.lua (f1 E2a, 1 min): what does a CET-made AnimFeature_PlayerMovement look like, and which inAir assignments throw?
-- E5 (e5on.lua) assigned f.inAir = true inside a pcall'd CF_TICK: if that throws, its ApplyFeature never ran.
-- Also returns the redscript probe's readback (LocoProbe.reds: what Cyberfall last wrote; "no probe" on an older build).
local f = NewObject('AnimFeature_PlayerMovement'); f:SetVerticalSpeed(-3.0); f.speed = 6.0
local okF, eF = pcall(function() f.inAir = 1.0 end)
local g = NewObject('AnimFeature_PlayerMovement')
local okB, eB = pcall(function() g.inAir = true end)
local okR, rb = pcall(function() return Game.CfLocoWriterState(Game.GetPlayer()) end)
return GameDump(f) .. ' | inAir=1.0 ' .. tostring(okF) .. ' ' .. tostring(eF) .. ' | inAir=true ' .. tostring(okB) .. ' ' .. tostring(eB)
  .. ' | dumpB ' .. GameDump(g) .. ' | probe ' .. (okR and tostring(rb) or ('ERR ' .. tostring(rb)))
