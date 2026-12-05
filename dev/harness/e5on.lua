local A, p = AnimationControllerComponent, Game.GetPlayer()
local s = NewObject('AnimFeature_PlayerLocomotionStateMachine'); s.inAirState = true
A.ApplyFeature(p, CName.new('LocomotionStateMachine'), s)
CF_TICK = function()
  local f = NewObject('AnimFeature_PlayerMovement')
  f:SetVerticalSpeed(-3.0); f.speed = 0.0; f.inAir = true
  A.ApplyFeature(p, CName.new('playerLocomotion'), f)
end
A.PushEvent(p, CName.new('StraightToFall')); A.PushEvent(p, CName.new('Fall'))
return 'fall hold on'
