-- prof-run.lua: per-frame profile while a Cyberfall wallrun runs (columns: see prof-sum.py; the last two are hips world X, Y).
-- Errors inside the sampler are counted, not hidden: PF_ERR (count), PF_ERR1 (first message), PF_MISS (frames with a slot missing).
PF = {}; PF_ERR = 0; PF_ERR1 = nil; PF_MISS = 0
CF_TICK = function(dt)
  local ok, err = pcall(function()
    local sys = Game.GetScriptableSystemsContainer():Get("CyberfallSystem")
    if not sys:Wall():Running() then return end
    local P = Game.GetPlayer(); local S = P:FindComponentByName(CName.new("slots"))
    local function q(n) local ok, wt = S:GetSlotTransform(CName.new(n)); if not ok then return nil end
      local o = wt:GetOrientation(); local p = wt:GetWorldPosition():ToVector4(); return o, p end
    local lo, lp = q("left_foot"); local ro, rp = q("right_foot"); local ho, hp = q("hips")
    if not (lo and ro and hp) then PF_MISS = PF_MISS + 1; return end
    -- the foot bone's local Z axis in world (rotate (0,0,1) by quaternion) and its pitch against the horizon
    local function axis(o, vx, vy, vz)
      local ux, uy, uz, s = o.i, o.j, o.k, o.r
      local cx, cy, cz = uy*vz-uz*vy, uz*vx-ux*vz, ux*vy-uy*vx
      local dx, dy, dz = uy*cz-uz*cy, uz*cx-ux*cz, ux*cy-uy*cx
      return vx+2*(s*cx+dx), vy+2*(s*cy+dy), vz+2*(s*cz+dz)
    end
    local lx, ly, lz = axis(lo, 1, 0, 0); local ly2x, ly2y, ly2z = axis(lo, 0, 1, 0); local lz3x, lz3y, lz3z = axis(lo, 0, 0, 1)
    local rx, ry, rz = axis(ro, 1, 0, 0); local ry2x, ry2y, ry2z = axis(ro, 0, 1, 0); local rz3x, rz3y, rz3z = axis(ro, 0, 0, 1)
    PF[#PF+1] = string.format("%.4f,%.4f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f", dt, hp.z, lz, ly2z, lz3z, rz, ry2z, rz3z, lp.z - hp.z, rp.z - hp.z, lx, rx, hp.x, hp.y)
  end)
  if not ok then PF_ERR = PF_ERR + 1; PF_ERR1 = PF_ERR1 or tostring(err) end
end
return "profiler on"
