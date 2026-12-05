#!/bin/sh
# prof-get.sh OUT.csv -> stop the profiler (CF_TICK=nil), save its frames to OUT.csv and print one status line
#   "frames=N n_err=E err_s=S err_h=H miss=M over=O cost_us=mean/max [first_err=...]"
# Works with prof2.lua (preallocated columns, formatted here by PF2_DUMP) and the older PF-string profilers (prof-run.lua,
# prof-ground.lua). OUT.csv is removed first and written atomically (OUT.csv.tmp, then mv) only when the fetch succeeded, so
# a failed fetch can never leave a previous trial's file in place. OUT.csv.meta keeps the status line, the transport
# replies and the row count check.
# Exit status (distinct on purpose; run-f1.sh treats 1, 2 and 4 as a harness ERROR for the trial):
#   0 frames saved, no error counted
#   1 frames saved, but the sampler or its hook counted errors (the CSV may be biased: quarantine it)
#   2 usage, or fetch/IO failure: the game call failed or timed out, the file could not be written, or the row count of the
#     file does not match what the game reported. No OUT.csv exists afterwards.
#   3 fetch ok, no frame recorded (empty OUT.csv)
#   4 the status call failed after the frames were saved (counts unknown: quarantine)
HERE=$(cd "$(dirname "$0")" && pwd)
[ -n "$1" ] || { echo "usage: prof-get.sh OUT.csv" >&2; exit 2; }
OUTF=$1; META="$OUTF.meta"
rm -f "$OUTF" "$OUTF.tmp" "$META" || { echo "prof-get: cannot remove old $OUTF" >&2; exit 2; }
r=$("$HERE/lua.sh" 'CF_TICK=nil
local rows = PF or {}
if PF2_DUMP and PF == PF2_ROWS then rows = PF2_DUMP() end
PF2_LAST_N = #rows
return tostring(#rows) .. "|" .. table.concat(rows, ";")'); rc=$?
if [ $rc -ne 0 ]; then
  echo "prof-get: fetch failed (lua.sh exit $rc): $(printf '%s' "$r" | cut -c1-200)" >&2
  printf 'fetch_failed rc=%s %s\n' "$rc" "$(printf '%s' "$r" | cut -c1-500)" > "$META"
  exit 2
fi
body=${r#OK }
want=${body%%|*}
case "$want" in ''|*[!0-9]*) echo "prof-get: malformed reply: $(printf '%s' "$r" | cut -c1-200)" >&2; printf 'malformed\n' > "$META"; exit 2;; esac
printf '%s\n' "${body#*|}" > "$OUTF.tmp" || { echo "prof-get: cannot write $OUTF.tmp" >&2; rm -f "$OUTF.tmp"; exit 2; }
got=$(tr ';' '\n' < "$OUTF.tmp" | grep -c ',')
if [ "$got" -ne "$want" ]; then
  echo "prof-get: row count mismatch (game $want, file $got)" >&2
  printf 'row_mismatch game=%s file=%s\n' "$want" "$got" > "$META"; rm -f "$OUTF.tmp"; exit 2
fi
mv -f "$OUTF.tmp" "$OUTF" || { echo "prof-get: cannot move $OUTF.tmp into place" >&2; rm -f "$OUTF.tmp"; exit 2; }
m=$("$HERE/lua.sh" 'local es, eh = PF2_ERR_S or 0, PF2_ERR_H or 0
local e = (PF_ERR or 0) + (CF_TICK_ERR or 0)
local cm, cx = 0, PF2_COST_MAX or 0
if (PF2_COST_N or 0) > 0 then cm = PF2_COST_SUM / PF2_COST_N end
local s = string.format("frames=%d n_err=%d err_s=%d err_h=%d miss=%d over=%d cost_us=%.0f/%.0f", PF2_LAST_N or 0, e, es, eh,
  PF_MISS or 0, PF2_OVER or 0, cm, cx)
if e > 0 then s = s .. " first_err=" .. tostring(PF_ERR1 or CF_TICK_ERR1) end
PF_ERR=0; PF_ERR1=nil; CF_TICK_ERR=nil; CF_TICK_ERR1=nil; PF2_ERR_S=0; PF2_ERR_H=0
return s'); mrc=$?
if [ $mrc -ne 0 ]; then
  echo "prof-get: status call failed (exit $mrc): $m" >&2
  printf 'frames_saved=%s status_failed rc=%s %s\n' "$got" "$mrc" "$m" > "$META"
  exit 4
fi
m=${m#OK }
echo "$m"
printf '%s\n' "$m" > "$META"
case "$m" in *" n_err=0 "*) ;; *) exit 1;; esac
[ "$got" -eq 0 ] && exit 3
exit 0
