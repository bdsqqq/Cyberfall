-- e2a.lua (f1 E2a, 1 min, DIAGNOSTIC ONLY): what does a CET-made AnimFeature_PlayerMovement look like, and which field
-- assignments throw? E5 (e5on.lua) assigned f.inAir = true inside a pcall'd CF_TICK: if that throws, its ApplyFeature never ran.
-- `inAir`/`speed`-as-field go through Codeware's @addField declarations (inAir: Bool), so `f.inAir = 1.0` is a coercion probe,
-- not evidence of a float field; the writers use the native setters (SetSpeed, SetVerticalSpeed) instead. A dump shows the
-- object CET built, never the graph's value. Also returns the redscript probe's readback (LocoProbe.reds; "no probe" on an
-- older build). Every probe is protected, so this returns OK unless there is no player.
if not Game.GetPlayer() then error('no player') end
local function try(fn) local ok, r = pcall(fn); return (ok and 'ok' or 'ERR') .. ' ' .. tostring(r) end
local f = NewObject('AnimFeature_PlayerMovement')
local setters = 'SetSpeed ' .. try(function() f:SetSpeed(6.0) end) .. ' | SetVerticalSpeed ' .. try(function() f:SetVerticalSpeed(-3.0) end)
local cF = try(function() f.inAir = 1.0 end)
local g = NewObject('AnimFeature_PlayerMovement')
local cB = try(function() g.inAir = true end)
local cS = try(function() g.speed = 6.0 end)
local okR, rb = pcall(function() return Game.CfLocoWriterState(Game.GetPlayer()) end)
return 'setters: ' .. setters .. ' | dumpF ' .. GameDump(f)
  .. ' | DIAG coercion inAir=1.0 ' .. cF .. ' | DIAG inAir=true ' .. cB .. ' | DIAG speed field ' .. cS .. ' | dumpB ' .. GameDump(g)
  .. ' | probe ' .. (okR and tostring(rb) or ('ERR ' .. tostring(rb)))
