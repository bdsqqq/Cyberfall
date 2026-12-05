#!/bin/sh
# setpose.sh NAME  -> set the pose mode (Mod Settings "Body pose") and Apply; prints the name read back, exit 1 if it differs.
# setpose.sh --get -> print the current pose mode name.
# NAME: Cycle|Off|Fall|Step|Glide|Orient|Sink|Hide|SlidePose|Clip|ClipLegs|ClipIK|ClipHold|Thruster (CyberfallPoseSetting,
#   values 0-13 in this order; the Clip modes need dev/asset-proto installed, Thruster dev/asset-proto-thr). An unknown name is refused before anything is sent.
HERE=$(cd "$(dirname "$0")" && pwd)
NAMES="Cycle Off Fall Step Glide Orient Sink Hide SlidePose Clip ClipLegs ClipIK ClipHold Thruster"
S="local s=Game.GetScriptableSystemsContainer():Get('CyberfallLocal.CyberfallLocalSettings'); if not s then error('no CyberfallLocalSettings') end"
name_of() { i=0; for n in $NAMES; do [ "$i" = "$1" ] && { echo "$n"; return 0; }; i=$((i + 1)); done; return 1; }
index_of() { i=0; for n in $NAMES; do [ "$n" = "$1" ] && { echo "$i"; return 0; }; i=$((i + 1)); done; return 1; }
if [ "$1" = --get ]; then
  r=$("$HERE/lua.sh" "$S; return EnumInt(s.poseMode)") || { echo "setpose.sh: $r" >&2; exit 1; }
  v=$(printf '%s' "${r#OK }" | tr -d '\r'); v=${v%%ULL}; v=${v%%LL}; name_of "$v" || { echo "setpose.sh: unknown pose value '$v'" >&2; exit 1; }
  exit 0
fi
want=$(index_of "$1") || { echo "setpose.sh: unknown pose '$1' (known: $NAMES)" >&2; exit 2; }
r=$("$HERE/lua.sh" "$S; s.poseMode=Enum.new('CyberfallPoseSetting','$1'); s:Apply(); return EnumInt(s.poseMode)") || { echo "setpose.sh: $r" >&2; exit 1; }
v=$(printf '%s' "${r#OK }" | tr -d '\r'); v=${v%%ULL}; v=${v%%LL}
[ "$v" = "$want" ] || { echo "setpose.sh: asked $1 ($want), game has $v" >&2; exit 1; }
echo "$1"
