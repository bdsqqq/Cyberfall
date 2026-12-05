-- CyberfallTestLane acceptance probe (CET console / lua.sh). Read-only: casts rays, moves nothing.
-- Rays start 3 m in front of the lane's run face (at face + 3n) and point along -n into the wall, at 0.4/0.9/1.4 m above
-- the floor plane, every 2 m along the lane. Pass: every ray hits within 3.00 +- 0.05 m with normal ~ +n.
-- Each sample is cast twice: flags (false,false) as in the brief, and (true,false) as Wallrun.reds:337 does.
local O = { x = -1115.3, y = 435.1 }
local T = { x = 0.5593013097715931, y = 0.828964441268611 }
local N = { x = -T.y, y = T.x }
local FACE_H, FLOOR_Z, S0, S1 = 3.0, 4.5, -42.0, -2.0
local function at(s, h, z) return Vector4.new(O.x + T.x * s + N.x * h, O.y + T.y * s + N.y * h, z, 1) end
local sq = Game.GetSpatialQueriesSystem()
local out, pass, total, worst = {}, 0, 0, 0
for s = S0 + 1, S1 - 1, 2 do
  for _, dz in ipairs({ 0.4, 0.9, 1.4 }) do
    for _, fl in ipairs({ { false, false }, { true, false } }) do
      local a, b = at(s, FACE_H + 3.0, FLOOR_Z + dz), at(s, FACE_H - 1.0, FLOOR_Z + dz)
      local ok, hit = sq:SyncRaycastByCollisionGroup(a, b, CName.new('Static'), fl[1], fl[2])
      total = total + 1
      local d = -1; if ok then local hp = hit.position; d = math.sqrt((hp.x-a.x)^2 + (hp.y-a.y)^2 + (hp.z-a.z)^2) end
      local nd = ok and (hit.normal.x * N.x + hit.normal.y * N.y) or 0
      local good = ok and math.abs(d - 3.0) <= 0.05 and nd > 0.98
      if good then pass = pass + 1 else
        out[#out + 1] = string.format('s=%.0f dz=%.1f flags=%s,%s hit=%s d=%.3f n.n=%.3f', s, dz, tostring(fl[1]),
          tostring(fl[2]), tostring(ok), d, nd)
      end
      if ok then worst = math.max(worst, math.abs(d - 3.0)) end
    end
  end
end
return string.format('lane probe %d/%d pass, worst |d-3|=%.3f m%s', pass, total, worst,
  (#out > 0) and ('\n' .. table.concat(out, '\n')) or '')
