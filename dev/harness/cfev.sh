#!/bin/sh
# cfev.sh mark start|end TAG  -> drain Cyberfall's CFEV buffer into cfev-live.log and append "CFMARK start|end TAG"
# cfev.sh slice TAG           -> print the lines of the LAST complete start..end interval of TAG; exit 1 if none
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
    # emits ONLY the last complete start..end interval of TAG (a re-used tag warns on stderr); exit 1 when none is complete.
    # Tags should be unique per attempt anyway (run-f1.sh: session nonce + step + attempt number).
    case "$2" in ''|*[!A-Za-z0-9_.-]*) echo "usage: cfev.sh slice TAG" >&2; exit 2;; esac
    ssh -o BatchMode=yes bdsqqq@lgo-z2e sh -s "$2" <<REMOTE
awk -v t="\$1" 'BEGIN { s = "CFMARK start " t; e = "CFMARK end " t; n = 0; pairs = 0; starts = 0 }
  { sub(/\r\$/, "") }
  \$0 == s { on = 1; starts++; n = 0; next }
  \$0 == e { if (on) { pairs++; m = n; for (i = 1; i <= n; i++) keep[i] = buf[i] } on = 0; next }
  on { buf[++n] = \$0 }
  END {
    if (!pairs) { print "cfev.sh: no complete interval for " t " (starts seen: " starts ")" > "/dev/stderr"; exit 1 }
    if (pairs > 1 || starts > pairs) print "cfev.sh: WARNING tag " t " has " pairs " complete / " starts " started intervals; emitting only the last complete one" > "/dev/stderr"
    for (i = 1; i <= m; i++) print keep[i]
  }' '$C/cfev-live.log'
REMOTE
    ;;
  *) echo "usage: cfev.sh mark start|end TAG | cfev.sh slice TAG" >&2; exit 2;;
esac
