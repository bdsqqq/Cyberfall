-- prof2.lua: per-frame leg profile on EVERY frame from load until prof-get.sh (f1 plan, H0). Unlike prof-run.lua it does not
-- wait for Running(): the `running` column flags wallrun frames, so the jump before the run and the landing after it are kept.
-- Storage: numbers go into preallocated per-column arrays (PF2_CAP frames, default 12000 = 200 s at 60 fps); nothing is
-- formatted while armed. prof-get.sh calls PF2_DUMP() once at the end, which formats the rows. Frames past the cap are
-- counted in PF2_OVER, not stored. PF is set to PF2_ROWS (a sentinel) so prof-get.sh can tell prof2 from prof-run.lua.
-- Globals read by prof-get.sh: PF_ERR (sample errors + hook errors), PF_ERR1 (first message), PF_MISS (frames with a slot
-- missing), PF2_ERR_S / PF2_ERR_H (sample / hook pcall errors separately), PF2_COST_* (sampler self-cost, see below).
-- Extras for the f1 experiments:
--   PF2_HOOK(dt)  optional per-frame function run after the sample (e2b-cet.lua's writer); its errors count in PF2_ERR_H.
--   PF2_MARK      set true by an experiment (e3a.lua) at its switch moment; the `mark` column is 1 from that frame on.
-- Columns 0-18 as before (see prof2-sum.py); appended:
--   19 flags  bit 1 L triangle clamped (hip->foot distance outside |thigh-shin|..thigh+shin: knee value invalid)
--             bit 2 R same   bit 4 gap: frames were missed (slot missing or sample error) since the previous stored row, so
--             vz/hs are NOT computed (written as nan)   bit 8 first row (no previous sample, vz/hs nan)
--   20 missed frames since the previous stored row (0 normally)
--   21 sampler self-cost of this frame, microseconds (os.clock delta around the sample; os.clock under Proton is an
--      approximation of this thread's time, compare between runs rather than trusting the absolute value)
-- Knee flexion: law of cosines on hip-joint -> foot-slot distance with the thigh/shin lengths of anatomy.lua (REPORT.md
-- section 3: woman 0.431/0.469 m, man 0.443/0.425 m, hip half-width 0.0765/0.083 m). The hip joint is the hips slot moved
-- sideways by the half-width along V's horizontal right (NOT the pelvis orientation: biased when the hips rotate or tilt);
-- the foot slot stands in for the ankle. Body from GetResolvedGenderName: "male"/"female", or "unknown" (female lengths used,
-- the runner treats unknown as not fingerprintable). Velocity: origin displacement over the elapsed time since the previous
-- stored row, only when no frame was missed in between.
local CAP = PF2_CAP or 12000
local NC = 22
local C = {}
for c = 1, NC do local a = {}; for i = 1, CAP do a[i] = 0 end; C[c] = a end
PF2_COLS = C; PF2_N = 0; PF2_OVER = 0
PF2_ROWS = {}; PF = PF2_ROWS
PF_ERR = 0; PF_ERR1 = nil; PF_MISS = 0; PF2_ERR_S = 0; PF2_ERR_H = 0; PF2_MARK = false; PF2_HOOK = nil
PF2_COST_SUM = 0.0; PF2_COST_MAX = 0.0; PF2_COST_N = 0

local sqrt, acos, deg, clock, max, min = math.sqrt, math.acos, math.deg, os.clock, math.max, math.min
local N_SLOTS, N_LF, N_RF, N_HIPS = CName.new("slots"), CName.new("left_foot"), CName.new("right_foot"), CName.new("hips")
local SYS_NAME = "CyberfallSystem"

local female, body = true, "unknown"
pcall(function()
  local n = Game.GetPlayer():GetResolvedGenderName()
  local s = n.value or Game.NameToString(n)
  if s == "Male" then female, body = false, "male" elseif s == "Female" then body = "female" end
end)
PF2_BODY = body
local TH, SH, HALF
if female then TH, SH, HALF = 0.431, 0.469, 0.0765 else TH, SH, HALF = 0.443, 0.425, 0.083 end
local DMIN, DMAX = math.abs(TH - SH), TH + SH
local K2 = 2 * TH * SH
local TT = TH * TH + SH * SH

-- cached refs, refreshed every REFRESH frames or after any sample error (lifecycle: a load replaces the player)
local REFRESH = 120
local P, S, sys, airOK, age = nil, nil, nil, false, REFRESH
local function refresh()
  P = Game.GetPlayer()
  S = P and P:FindComponentByName(N_SLOTS) or nil
  sys = Game.GetScriptableSystemsContainer():Get(SYS_NAME)
  airOK = sys ~= nil and pcall(function() return sys.airborne end)
  age = 0
end

local T, prevT, prevX, prevY, prevZ = 0.0, nil, 0, 0, 0
local missed = 0

local function flex(d) -- returns knee flexion deg and clamp flag
  local c = (TT - d * d) / K2
  local bad = (d < DMIN or d > DMAX) and 1 or 0
  return 180 - deg(acos(max(-1, min(1, c)))), bad
end
local function axisz(o) -- world z of the bone's local X axis (rotate (1,0,0) by the quaternion i j k r)
  return 2 * (o.r * -o.j + o.i * o.k)
end

local function sample(dt)
  if age >= REFRESH or not S then refresh() end
  age = age + 1
  local running, air = 0, -1
  if sys then
    if sys:Wall():Running() then running = 1 end
    if airOK then local a = sys.airborne; if a ~= nil then air = a and 1 or 0 end end
  end
  local okL, lw = S:GetSlotTransform(N_LF)
  local okR, rw = S:GetSlotTransform(N_RF)
  local okH, hw = S:GetSlotTransform(N_HIPS)
  if not (okL and okR and okH) then PF_MISS = PF_MISS + 1; missed = missed + 1; return end
  local lo, ro = lw:GetOrientation(), rw:GetOrientation()
  local lp, rp, hp = lw:GetWorldPosition():ToVector4(), rw:GetWorldPosition():ToVector4(), hw:GetWorldPosition():ToVector4()
  local pp = P:GetWorldPosition()
  local flags, vz, hs = 0, 0 / 0, 0 / 0
  if prevT == nil then flags = 8
  elseif missed > 0 then flags = 4
  else
    local e = T - prevT
    if e > 0 then vz = (pp.z - prevZ) / e; hs = sqrt((pp.x - prevX) ^ 2 + (pp.y - prevY) ^ 2) / e end
  end
  prevT, prevX, prevY, prevZ = T, pp.x, pp.y, pp.z
  local fw = P:GetWorldForward(); local fl = sqrt(fw.x * fw.x + fw.y * fw.y)
  local rx, ry = 0, 0
  if fl > 1e-6 then rx, ry = fw.y / fl, -fw.x / fl end
  local lhx, lhy = hp.x - rx * HALF, hp.y - ry * HALF
  local rhx, rhy = hp.x + rx * HALF, hp.y + ry * HALF
  local ld = sqrt((lp.x - lhx) ^ 2 + (lp.y - lhy) ^ 2 + (lp.z - hp.z) ^ 2)
  local rd = sqrt((rp.x - rhx) ^ 2 + (rp.y - rhy) ^ 2 + (rp.z - hp.z) ^ 2)
  local lf, lb = flex(ld); local rf, rb = flex(rd)
  flags = flags + lb + 2 * rb
  local n = PF2_N + 1
  if n > CAP then PF2_OVER = PF2_OVER + 1; return end
  PF2_N = n
  C[1][n] = dt; C[2][n] = T; C[3][n] = running; C[4][n] = air; C[5][n] = PF2_MARK and 1 or 0
  C[6][n] = hp.x; C[7][n] = hp.y; C[8][n] = hp.z; C[9][n] = pp.z; C[10][n] = vz; C[11][n] = hs
  C[12][n] = lp.z - hp.z; C[13][n] = rp.z - hp.z; C[14][n] = ld; C[15][n] = rd; C[16][n] = lf; C[17][n] = rf
  C[18][n] = axisz(lo); C[19][n] = axisz(ro); C[20][n] = flags; C[21][n] = missed
  missed = 0
  return n
end

CF_TICK = function(dt)
  local c0 = clock()
  T = T + dt
  local ok, res = pcall(sample, dt)
  if not ok then
    PF2_ERR_S = PF2_ERR_S + 1; PF_ERR = PF_ERR + 1; PF_ERR1 = PF_ERR1 or tostring(res); missed = missed + 1; S = nil
  end
  local us = (clock() - c0) * 1e6
  if ok and res then C[22][res] = us end
  PF2_COST_SUM = PF2_COST_SUM + us; PF2_COST_N = PF2_COST_N + 1; if us > PF2_COST_MAX then PF2_COST_MAX = us end
  local h = PF2_HOOK
  if h then
    local okH, errH = pcall(h, dt)
    if not okH then PF2_ERR_H = PF2_ERR_H + 1; PF_ERR = PF_ERR + 1; PF_ERR1 = PF_ERR1 or ("hook: " .. tostring(errH)) end
  end
end

local FMT = "%.4f,%.4f,%d,%d,%d,%.3f,%.3f,%.4f,%.4f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.1f,%.1f,%.3f,%.3f,%d,%d,%.0f"
-- PF2_DUMP() -> array of CSV rows (formatted now, once). prof-get.sh concatenates them.
PF2_DUMP = function()
  local out, f = {}, string.format
  for i = 1, PF2_N do
    out[i] = f(FMT, C[1][i], C[2][i], C[3][i], C[4][i], C[5][i], C[6][i], C[7][i], C[8][i], C[9][i], C[10][i], C[11][i],
      C[12][i], C[13][i], C[14][i], C[15][i], C[16][i], C[17][i], C[18][i], C[19][i], C[20][i], C[21][i], C[22][i])
  end
  return out
end
return "prof2 on body=" .. PF2_BODY .. " cap=" .. CAP
