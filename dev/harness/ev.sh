#!/bin/sh
# ev.sh NAME -> AnimationControllerComponent.PushEvent(player, NAME)
./lua.sh "AnimationControllerComponent.PushEvent(Game.GetPlayer(), CName.new('$1')); return 'pushed $1'"
