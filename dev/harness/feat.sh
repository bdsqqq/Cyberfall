#!/bin/sh
# feat.sh CLASS FIELD VALUE NAME -> ApplyFeature(player, NAME, CLASS{FIELD=VALUE})
./lua.sh "local f=NewObject('$1'); f.$2=$3; AnimationControllerComponent.ApplyFeature(Game.GetPlayer(), CName.new('$4'), f); return '$1.$2=$3'"
