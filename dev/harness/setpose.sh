#!/bin/sh
# setpose.sh Cycle|Off|Fall|Step|Glide  (names of CyberfallPoseSetting in the installed build)
./lua.sh "local s=Game.GetScriptableSystemsContainer():Get('CyberfallLocal.CyberfallLocalSettings'); s.poseMode=Enum.new('CyberfallPoseSetting','$1'); s:Apply(); return tostring(s.poseMode)"
