#!/bin/sh
# meshes.sh off|on [lua-condition-on-n]  -> toggles every enabled mesh component whose name does NOT start with a0_ / is not shadow.
# state kept in global CF_OFF so "on" restores exactly what was switched off.
if [ "$1" = off ]; then
./lua.sh "CF_OFF={}; for _,c in ipairs(Game.GetPlayer():GetComponents()) do local n=c:GetName().value; local cn=c:GetClassName().value; if (cn:find('Mesh') or cn:find('Skinned')) and c:IsEnabled() and not n:find('^a0_') and not n:find('shadow') and not n:find('^q_') then c:Toggle(false); CF_OFF[#CF_OFF+1]=c end end; return #CF_OFF"
else
./lua.sh "for _,c in ipairs(CF_OFF or {}) do c:Toggle(true) end; CF_OFF=nil; return 'restored'"
fi
