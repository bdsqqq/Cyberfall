#!/bin/sh
# keep.sh LUA_PATTERNS OUT -> switch off ALL enabled non-arm meshes EXCEPT those matching the patterns; walk; shot; restore
PATS="$1"; OUT=$2
./lua.sh "CF_OFF={}; local r={}; for _,c in ipairs(Game.GetPlayer():GetComponents()) do local n=c:GetName().value; local cn=c:GetClassName().value; if (cn:find('Mesh') or cn:find('Skinned')) and c:IsEnabled() and not n:find('^a0_') and not n:find('shadow') and not n:find('^q_') then local keep=false; for _,p in ipairs({$PATS}) do if n:find(p) then keep=true end end; if not keep then c:Toggle(false); CF_OFF[#CF_OFF+1]=c else r[#r+1]=n end end end; return 'kept: '..table.concat(r,',')" | cut -c1-200
./k.sh "d W" "s 900"; ./shot.sh $OUT >/dev/null; ./k.sh "u W" "s 300"
./lua.sh "for _,c in ipairs(CF_OFF or {}) do c:Toggle(true) end; CF_OFF=nil; return 'restored'" >/dev/null
sleep 3; sips -Z 640 $OUT.png --out $OUT-t.png >/dev/null
