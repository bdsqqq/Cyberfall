FM = { lf = {}, rf = {}, n = 0 }
CF_TICK = function(dt)
  pcall(function()
    local sys = Game.GetScriptableSystemsContainer():Get("CyberfallSystem")
    if not sys:Wall():Running() then return end
    local P = Game.GetPlayer(); local S = P:FindComponentByName(CName.new("slots"))
    local f = P:GetWorldForward(); local fl = math.sqrt(f.x*f.x + f.y*f.y); local fx, fy = f.x/fl, f.y/fl
    local okh, hw = S:GetSlotTransform(CName.new("hips")); if not okh then return end
    local h = hw:GetWorldPosition():ToVector4()
    local function rel(n)
      local ok, wt = S:GetSlotTransform(CName.new(n)); if not ok then return nil end
      local a = wt:GetWorldPosition():ToVector4()
      local dx, dy, dz = a.x - h.x, a.y - h.y, a.z - h.z
      return { dx*fx + dy*fy, dx*fy - dy*fx, dz }          -- fwd, right, up from the hips
    end
    local l, r = rel("left_foot"), rel("right_foot")
    if l and r then FM.lf[#FM.lf+1] = l; FM.rf[#FM.rf+1] = r; FM.n = FM.n + 1 end
  end)
end
return "foot tap on"
