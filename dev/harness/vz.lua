VZ = {}
local last, lt = nil, nil
CF_TICK = function(dt)
  local p = Game.GetPlayer(); local v = p:GetWorldPosition()
  if last then VZ[#VZ+1] = string.format("%.2f", (v.z - last) / math.max(dt, 0.001)) end
  last = v.z
end
return "vz tap on"
