#!/bin/sh
# prof-get.sh OUT.csv -> stop the profiler (CF_TICK=nil), save PF to OUT.csv and print "frames=N n_err=E miss=M [first_err=...]".
# PF_ERR/PF_ERR1 are prof-run.lua's / prof-ground.lua's own error count and first message (their pcall used to hide them);
# CF_TICK_ERR comes from cfharness when the hook itself throws. Exit 1 when the game call fails or any error was counted,
# 3 when no frame was recorded.
HERE=$(cd "$(dirname "$0")" && pwd)
[ -n "$1" ] || { echo "usage: prof-get.sh OUT.csv" >&2; exit 2; }
r=$("$HERE/lua.sh" 'CF_TICK=nil; return table.concat(PF or {}, ";")') || { echo "prof-get: $r" >&2; exit 1; }
printf '%s\n' "${r#OK }" > "$1"
m=$("$HERE/lua.sh" 'local e=(PF_ERR or 0)+(CF_TICK_ERR or 0); local s=string.format("frames=%d n_err=%d miss=%d", #(PF or {}), e, PF_MISS or 0); if e>0 then s=s.." first_err="..tostring(PF_ERR1 or CF_TICK_ERR1) end; PF_ERR=0; PF_ERR1=nil; CF_TICK_ERR=nil; CF_TICK_ERR1=nil; return s') || { echo "prof-get: $m" >&2; exit 1; }
m=${m#OK }
echo "$m"
case "$m" in *" n_err=0 "*) ;; *) exit 1;; esac
case "$m" in "frames=0 "*) exit 3;; esac
exit 0
