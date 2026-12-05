#!/bin/sh
# drain.sh -> prints the CFEV lines buffered in the game since the last drain (and appends them to cfev-live.log).
# Interactive peeking only: cfharness drains the same buffer every 0.25 s, so this usually prints little or nothing. For a
# trial's events use cfev.sh (start/end markers in cfev-live.log).
"$(cd "$(dirname "$0")" && pwd)/lua.sh" 'local s=Game.GetScriptableSystemsContainer():Get("CyberfallSystem"); local l=s:DrainLines(); local f=io.open("cfev-live.log","a"); for _,x in ipairs(l) do f:write(x,"\n") end f:close(); return table.concat(l,"\n")' | sed 's/^OK //'
