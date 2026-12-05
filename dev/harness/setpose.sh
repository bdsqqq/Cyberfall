#!/bin/sh
# setpose.sh Cycle|Off|Fall|Step|Glide|Orient|Sink|Hide|SlidePose|Clip|ClipLegs|ClipIK|ClipHold
#   (names of CyberfallPoseSetting in the installed build; the Clip modes need dev/asset-proto installed)
./lua.sh "local s=Game.GetScriptableSystemsContainer():Get('CyberfallLocal.CyberfallLocalSettings'); s.poseMode=Enum.new('CyberfallPoseSetting','$1'); s:Apply(); return tostring(s.poseMode)"
