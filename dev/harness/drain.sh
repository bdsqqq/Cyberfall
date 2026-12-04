#!/bin/sh
# drain.sh -> prints the CFEV lines buffered in the game since the last drain (and appends them to cfev-live.log)
/tmp/cf-harness/lua.sh 'local s=Game.GetScriptableSystemsContainer():Get("CyberfallSystem"); local l=s:DrainLines(); local f=io.open("cfev-live.log","a"); for _,x in ipairs(l) do f:write(x,"\n") end f:close(); return table.concat(l,"\n")' | sed 's/^OK //'
