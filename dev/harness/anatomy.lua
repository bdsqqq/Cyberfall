-- anatomy.lua (DEV, rig only): read V's joints from slots, compute joint angles, FAIL when one leaves its range.
-- NOT RUN. API spellings (GetSlotTransform one-arg form, GetWorldPosition, GetOrientation) need one check in the CET console.
-- usage from lua.sh:  dofile-style paste, then  return CF_ANAT(wallNx, wallNy)   (wall normal pointing away from the wall; 0,0 = none)
local K = { thigh = 0.431, shin = 0.469, hipHalf = 0.0765,   -- woman's rig (REPORT.md section 3); man: 0.443, 0.425, 0.083
            upper = 0.30, fore = 0.26 }                     -- ESTIMATES: replace with FK lengths Arm->ForeArm->Hand from the .rig json
local function V(x, y, z) return { x = x, y = y, z = z } end
local function sub(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
local function add(a, b, s) return V(a.x + b.x * s, a.y + b.y * s, a.z + b.z * s) end
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function len(a) return math.sqrt(dot(a, a)) end
local function deg(r) return r * 180 / math.pi end
local function interior(a, b, d)                             -- angle at the middle joint of a two-bone chain, 180 = straight
  local c = (a * a + b * b - d * d) / (2 * a * b)
  return deg(math.acos(math.max(-1, math.min(1, c))))
end
local function rot(q, v)                                     -- rotate v by quaternion q (i j k r)
  local ux, uy, uz, s = q.i, q.j, q.k, q.r
  local cx, cy, cz = uy * v.z - uz * v.y, uz * v.x - ux * v.z, ux * v.y - uy * v.x
  local dx, dy, dz = uy * cz - uz * cy, uz * cx - ux * cz, ux * cy - uy * cx
  return V(v.x + 2 * (s * cx + dx), v.y + 2 * (s * cy + dy), v.z + 2 * (s * cz + dz))
end
local function slot(c, name)
  local ok, wt = c:GetSlotTransform(CName.new(name))
  if not ok or not wt then return nil end
  local p = wt:GetWorldPosition():ToVector4()
  return V(p.x, p.y, p.z), wt:GetOrientation()
end

CF_ANAT = function(nx, ny)
  local P = Game.GetPlayer()
  local S, I = P:FindComponentByName(CName.new('slots')), P:FindComponentByName(CName.new('ItemAttachmentSlots'))
  local fw = P:GetWorldForward(); local f = V(fw.x, fw.y, 0); local fl = len(f); f = V(f.x / fl, f.y / fl, 0)
  local r = V(f.y, -f.x, 0)                                  -- V's right
  local up = V(0, 0, 1)
  local out, fails = {}, {}
  local function chk(name, v, lo, hi)
    out[#out + 1] = string.format('%s=%.0f', name, v)
    if v < lo or v > hi then fails[#fails + 1] = string.format('%s %.0f not in [%d,%d]', name, v, lo, hi) end
  end
  local hips = slot(S, 'hips')
  for _, s in ipairs({ { 'l', 'left_foot', -1 }, { 'r', 'right_foot', 1 } }) do
    local foot, fq = slot(S, s[2])
    if hips and foot then
      local L = sub(foot, add(hips, r, s[3] * K.hipHalf))    -- hip joint -> ankle
      local d = len(L)
      if d > K.thigh + K.shin + 0.02 then fails[#fails + 1] = s[1] .. '_leg stretched ' .. string.format('%.2f', d) end
      chk(s[1] .. '_knee_flex', 180 - interior(K.thigh, K.shin, d), 0, 135)
      chk(s[1] .. '_hip_flex', deg(math.atan2(dot(L, f), -dot(L, up))), -20, 120)       -- leg LINE, not the thigh: see note
      chk(s[1] .. '_hip_abd', deg(math.atan2(dot(L, r) * s[3], -dot(L, up))), -30, 45)  -- + away from the midline
      if fq then                                             -- ankle roll: foot bone axis change against the Off-pose reference
        CF_ANAT_REF = CF_ANAT_REF or {}
        local ax = rot(fq, V(0, 0, 1))
        if CF_ANAT_SETREF then CF_ANAT_REF[s[1]] = { ax = ax, L = L } end
        local ref = CF_ANAT_REF[s[1]]
        if ref then
          local a0 = deg(math.acos(math.max(-1, math.min(1, dot(ref.ax, ref.L) / len(ref.L)))))
          local a1 = deg(math.acos(math.max(-1, math.min(1, dot(ax, L) / d))))
          chk(s[1] .. '_ankle_delta', math.abs(a1 - a0), 0, 15)                        -- tightest ankle limit (eversion)
        end
      end
    else fails[#fails + 1] = s[1] .. '_leg slots missing' end
  end
  for _, s in ipairs({ { 'l', 'LeftArm', 'LeftHand', -1 }, { 'r', 'RightArm', 'RightHand', 1 } }) do
    local sh = slot(I, s[2]); local hand = slot(I, s[3])
    if sh and hand then
      local A = sub(hand, sh); local d = len(A)
      if d > K.upper + K.fore + 0.02 then fails[#fails + 1] = s[1] .. '_arm stretched ' .. string.format('%.2f', d) end
      chk(s[1] .. '_elbow_flex', 180 - interior(K.upper, K.fore, d), 0, 145)
      chk(s[1] .. '_sh_flex', deg(math.atan2(dot(A, f), -dot(A, up))), -60, 180)
      chk(s[1] .. '_sh_abd', deg(math.atan2(dot(A, r) * s[4], -dot(A, up))), -30, 180)
      if nx and (nx ~= 0 or ny ~= 0) then                    -- wall-side arm: does the arm line point at the wall?
        local toWall = -(A.x * nx + A.y * ny) / d
        out[#out + 1] = string.format('%s_arm_to_wall=%.2f', s[1], toWall)
      end
    end
  end
  CF_ANAT_SETREF = nil
  return (#fails == 0 and 'ANAT PASS ' or 'ANAT FAIL [' .. table.concat(fails, '; ') .. '] ') .. table.concat(out, ' ')
end
return 'anatomy loaded'
