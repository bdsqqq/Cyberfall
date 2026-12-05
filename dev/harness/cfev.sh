#!/bin/sh
# cfev.sh mark start|end TAG  -> drain Cyberfall's CFEV buffer into cfev-live.log and append "CFMARK start|end TAG"
# cfev.sh slice TAG           -> print the cfev-live.log lines between those two markers; exit 1 if either is missing
# Per-run event collection without racing cfharness's background drain (cfharness/init.lua appends every 0.25 s): the mark
# runs in the same Lua callback as that drain, so draining the remainder and writing the marker cannot interleave with it,
# and the end mark's own drain picks up whatever was logged after the last background append. Never use drain.sh in a
# trial: its reply is only what the background drain had not taken yet.
HERE=$(cd "$(dirname "$0")" && pwd)
C='/home/bdsqqq/.local/share/Steam/steamapps/common/Cyberpunk 2077/bin/x64/plugins/cyber_engine_tweaks/mods/cfharness'
case "$1" in
  mark)
    case "$2" in start|end) ;; *) echo "usage: cfev.sh mark start|end TAG" >&2; exit 2;; esac
    case "$3" in ''|*[!A-Za-z0-9_.-]*) echo "cfev.sh: bad tag '$3'" >&2; exit 2;; esac
    r=$("$HERE/lua.sh" "local s=Game.GetScriptableSystemsContainer():Get('CyberfallSystem'); local f=assert(io.open('cfev-live.log','a')); local n=0; if s then for _,x in ipairs(s:DrainLines()) do f:write(x,'\n'); n=n+1 end end; f:write('CFMARK $2 $3\n'); f:close(); return 'marked $2 $3 after '..n")
    rc=$?; printf '%s\n' "$r"; exit $rc;;
  slice)
    case "$2" in ''|*[!A-Za-z0-9_.-]*) echo "usage: cfev.sh slice TAG" >&2; exit 2;; esac
    ssh -o BatchMode=yes bdsqqq@lgo-z2e sh -s "$2" <<REMOTE
awk -v t="\$1" 'BEGIN { s = "CFMARK start " t; e = "CFMARK end " t }
  \$0 == s { on = 1; seen = 1; next }
  \$0 == e { if (on) done = 1; on = 0; next }
  on { print }
  END { if (!done) { print "cfev.sh: markers for " t " not found (start seen: " (seen ? "yes" : "no") ")" > "/dev/stderr"; exit 1 } }' '$C/cfev-live.log'
REMOTE
    ;;
  *) echo "usage: cfev.sh mark start|end TAG | cfev.sh slice TAG" >&2; exit 2;;
esac
