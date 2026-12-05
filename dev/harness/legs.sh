#!/bin/sh
# legs.sh on|off -> toggles V's visible legs in first person: pants and shoe garments, thighs/calves/feet, and the base body mesh + seamfix
V=$([ "$1" = on ] && echo true || echo false)
./lua.sh "local p=Game.GetPlayer(); local r={}; for _,c in ipairs(p:GetComponents()) do local n=c:GetName().value; if ((n:find('^l1_') or n:find('^s1_')) and not n:find('shadow')) or n=='thighs' or n=='calves' or n=='feet' or n=='t0_000_pwa_base__full' or n=='t0_000_pwa_base__full_seamfix' then c:Toggle($V); r[#r+1]=n end end; return table.concat(r,' ')"
