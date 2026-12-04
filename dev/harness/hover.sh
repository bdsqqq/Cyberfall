#!/bin/sh
# hover.sh N -> sends AnimFeature_HoverJumpData.state = N to the player's graph (0 none, 1 hover, 2 landing)
./lua.sh "local f=NewObject('AnimFeature_HoverJumpData'); f.state=$1; AnimationControllerComponent.ApplyFeature(Game.GetPlayer(), CName.new('HoverJumpData'), f); return 'state $1'"
