#!/bin/sh
# wrapper-off.sh -> one-shot, unconditional clear of BOTH asset-route anim wrappers (cyberfall_wallrun, cyberfall_wallrun_legs),
#   whatever set them (a run, clip-ground.sh, a hand CET call). Queues raw AnimWrapperWeightSetter events (work on any build)
#   and, when the build has it, CfWallrunWrapperClearAll (updates the readback). Prints the readback
#   (Game.CfWallrunWrapperState: last values QUEUED, not the engine weight). Exit 0 only when the game answered OK.
HERE=$(cd "$(dirname "$0")" && pwd)
"$HERE/lua.sh" "local p=Game.GetPlayer(); if not p then error('no player') end
for _,k in ipairs({'cyberfall_wallrun','cyberfall_wallrun_legs'}) do local e=NewObject('AnimWrapperWeightSetter'); e.key=CName.new(k); e.value=0.0; p:QueueEvent(e) end
local ok, st = pcall(function() Game.CfWallrunWrapperClearAll(p); return Game.CfWallrunWrapperState(p) end)
return 'both wrappers cleared; ' .. (ok and tostring(st) or 'no readback in this build')"
