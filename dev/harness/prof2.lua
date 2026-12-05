-- prof2.lua: per-frame leg profile on EVERY frame from load until prof-get.sh (f1 plan, H0). Unlike prof-run.lua it does not
-- wait for Running(): the `running` column flags wallrun frames, so the jump before the run and the landing after it are kept.
-- Same globals as prof-run.lua (PF rows, PF_ERR count, PF_ERR1 first message, PF_MISS frames with a slot missing), so
-- prof-get.sh saves it unchanged. Columns: see prof2-sum.py.
-- Extras for the f1 experiments:
--   PF2_HOOK(dt)  optional per-frame function run after the sample (e2b-cet.lua's writer); its errors count in PF_ERR too.
--   PF2_MARK      set true by an experiment (e3a.lua) at its switch moment; the `mark` column is 1 from that frame on.
-- Knee flexion: law of cosines on hip-joint -> foot-slot distance with the thigh/shin lengths of anatomy.lua (REPORT.md
-- section 3: woman 0.431/0.469 m, man 0.443/0.425 m, hip half-width 0.0765/0.083 m). The hip joint is the hips slot moved
-- sideways by the half-width along V's right; the foot slot stands in for the ankle. Body from GetResolvedGenderName.
PF = {}; PF_ERR = 0; PF_ERR1 = nil; PF_MISS = 0; PF2_MARK = false; PF2_HOOK = nil
local P0 = Game.GetPlayer()
local female = true
pcall(function() local n = P0:GetResolvedGenderName(); female = (n.value or Game.NameToString(n)) ~= "Male" end)
local K = female and { thigh = 0.431, shin = 0.469, half = 0.0765 } or { thigh = 0.443, shin = 0.425, half = 0.083 }
PF2_BODY = female and "female" or "male"
local T, prev = 0.0, nil
local function flex(d)
  local c = (K.thigh * K.thigh + K.shin * K.shin - d * d) / (2 * K.thigh * K.shin)
  return 180 - math.deg(math.acos(math.max(-1, math.min(1, c))))
end
local function axisz(o) -- world z of the bone's local X axis (rotate (1,0,0) by the quaternion i j k r)
  local ux, uy, uz, s = o.i, o.j, o.k, o.r
  local cx, cy, cz = 0, uz, -uy
  local dz = ux * cy - uy * cx
  return 2 * (s * cz + dz)
end
CF_TICK = function(dt)
  local ok, err = pcall(function()
    T = T + dt
    local P = Game.GetPlayer(); local S = P:FindComponentByName(CName.new("slots"))
    local sys = Game.GetScriptableSystemsContainer():Get("CyberfallSystem")
    local running, air = 0, -1
    if sys then
      if sys:Wall():Running() then running = 1 end
      local okA, a = pcall(function() return sys.airborne end)
      if okA and a ~= nil then air = a and 1 or 0 end
    end
    local function q(n) local okS, wt = S:GetSlotTransform(CName.new(n)); if not okS then return nil end
      return wt:GetOrientation(), wt:GetWorldPosition():ToVector4() end
    local lo, lp = q("left_foot"); local ro, rp = q("right_foot"); local _, hp = q("hips")
    if not (lo and ro and hp) then PF_MISS = PF_MISS + 1; return end
    local pp = P:GetWorldPosition()
    local vz, hs = 0.0, 0.0
    if prev and dt > 0 then vz = (pp.z - prev.z) / dt; hs = math.sqrt((pp.x - prev.x) ^ 2 + (pp.y - prev.y) ^ 2) / dt end
    prev = { x = pp.x, y = pp.y, z = pp.z }
    local fw = P:GetWorldForward(); local fl = math.sqrt(fw.x * fw.x + fw.y * fw.y)
    local rx, ry = 0, 0
    if fl > 1e-6 then rx, ry = fw.y / fl, -fw.x / fl end
    local function dist(fp, side)
      local hx, hy = hp.x + rx * side * K.half, hp.y + ry * side * K.half
      return math.sqrt((fp.x - hx) ^ 2 + (fp.y - hy) ^ 2 + (fp.z - hp.z) ^ 2)
    end
    local ld, rd = dist(lp, -1), dist(rp, 1)
    PF[#PF + 1] = string.format("%.4f,%.4f,%d,%d,%d,%.3f,%.3f,%.4f,%.4f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.1f,%.1f,%.3f,%.3f",
      dt, T, running, air, PF2_MARK and 1 or 0, hp.x, hp.y, hp.z, pp.z, vz, hs, lp.z - hp.z, rp.z - hp.z, ld, rd,
      flex(ld), flex(rd), axisz(lo), axisz(ro))
  end)
  if not ok then PF_ERR = PF_ERR + 1; PF_ERR1 = PF_ERR1 or tostring(err) end
  if PF2_HOOK then
    local okH, errH = pcall(PF2_HOOK, dt)
    if not okH then PF_ERR = PF_ERR + 1; PF_ERR1 = PF_ERR1 or ("hook: " .. tostring(errH)) end
  end
end
return "prof2 on body=" .. PF2_BODY
