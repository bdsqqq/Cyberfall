#!/bin/sh
# grp.sh LUA_PATTERN_LIST -> switch off enabled meshes whose name matches any pattern, walk, shoot, restore. prints which toggled.
PATS="$1"; OUT=$2
./lua.sh "CF_OFF={}; local r={}; for _,c in ipairs(Game.GetPlayer():GetComponents()) do local n=c:GetName().value; if c:IsEnabled() then for _,p in ipairs({$PATS}) do if n:find(p) then c:Toggle(false); CF_OFF[#CF_OFF+1]=c; r[#r+1]=n; break end end end end; return table.concat(r,',')" | cut -c1-300
./k.sh "d W" "s 900"; ./shot.sh $OUT >/dev/null; ./k.sh "u W" "s 300"
./lua.sh "for _,c in ipairs(CF_OFF or {}) do c:Toggle(true) end; CF_OFF=nil; return 'restored'" >/dev/null
sleep 3; sips -Z 640 $OUT.png --out $OUT-t.png >/dev/null
