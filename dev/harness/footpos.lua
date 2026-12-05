local P=Game.GetPlayer(); local S=P:FindComponentByName(CName.new("slots"))
local function rel(n) local ok,wt=S:GetSlotTransform(CName.new(n)); if not ok then return "none" end
  local a=wt:GetWorldPosition():ToVector4(); local o=P:GetWorldPosition(); local f=P:GetWorldForward()
  local dx,dy,dz=a.x-o.x,a.y-o.y,a.z-o.z; local fwd=dx*f.x+dy*f.y; local rgt=dx*f.y-dy*f.x
  return string.format("%s fwd=%.2f right=%.2f up=%.2f",n,fwd,rgt,dz) end
return rel("left_foot").." | "..rel("right_foot")
