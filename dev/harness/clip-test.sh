#!/bin/sh
# clip-test.sh [MODES...] -> asset-route A/B on the test wall (dev/asset-proto/README.md). For each pose mode (default:
#   Off Glide Clip ClipLegs ClipIK ClipHold): set it, run the profile loop's wallrun at level pitch with prof-run.lua on,
#   save prof-<mode>.csv, then a second identical run at -70 deg pitch recorded to clip-<mode>.mp4 (profiled too, as
#   prof-<mode>-p70.csv, plus clip-<mode>.cfev). Ends with prof-sum.py over every csv. Mac side; needs the installed build
#   with the Clip modes, the CyberfallWallrunLegs .archive/.archive.xl in archive/pc/mod, and the game at the test wall.
#   Restore the saves afterwards (docs/method.md).
cd /tmp/cf-harness
MODES=${*:-Off Glide Clip ClipLegs ClipIK ClipHold}
OUT=${CF_CLIP_OUT:-/tmp/cf-harness/clip-$(date +%m%d-%H%M)}
mkdir -p "$OUT"
RUN() { ./k.sh 'd W' 's 250' 'd LSHIFT' 's 700' 't SPACE 90' 's 1900' 'u W' 'u LSHIFT' 's 300'; }
GETPF() { ./lua.sh 'CF_TICK=nil; return table.concat(PF or {}, ";")' | sed 's/^OK //' > "$1"; }
for m in $MODES; do
  echo "== $m: $(./setpose.sh "$m")"
  # level-pitch profile run (same keystrokes as the 5 Dec profile loop)
  ./look.sh 0 >/dev/null
  ./place.sh 6 0.9 -12 >/dev/null
  ./drain.sh >/dev/null
  ./lua.sh "$(cat prof-run.lua)" >/dev/null
  RUN
  GETPF "$OUT/prof-$m.csv"
  ./drain.sh > "$OUT/prof-$m.cfev"
  echo "   profile: $(tr ';' '\n' < "$OUT/prof-$m.csv" | grep -c ,) frames, runs=$(grep -c '"ev":"run_start"' "$OUT/prof-$m.cfev") $(grep -o '"dur":[0-9.]*' "$OUT/prof-$m.cfev" | tr '\n' ' ')"
  # recorded run, camera pitched down 70 deg (look.sh: negative is down)
  ./place.sh 6 0.9 -12 >/dev/null
  ./look.sh -70 >/dev/null
  ./drain.sh >/dev/null
  ./lua.sh "$(cat prof-run.lua)" >/dev/null
  ./vrec.sh start "clip-$m"
  RUN
  ./vrec.sh stop "clip-$m"
  GETPF "$OUT/prof-$m-p70.csv"
  ./drain.sh > "$OUT/clip-$m.cfev"
  mv -f "/tmp/cf-harness/clip-$m.mp4" "$OUT/" 2>/dev/null
  ./look.sh 0 >/dev/null
  # the wrapper must be back at 0 after the run: a leak shows as pose_leak in the cfev
  grep -q '"ev":"pose_leak"' "$OUT/prof-$m.cfev" "$OUT/clip-$m.cfev" && echo "   WARNING pose_leak logged"
done
./setpose.sh Glide >/dev/null
./lua.sh 'Game.CfWallrunLegsWrapper(Game.GetPlayer(), false); return "wrappers cleared"' >/dev/null
echo "== summary ($OUT)"
python3 -I ./prof-sum.py "$OUT"/prof-*.csv
