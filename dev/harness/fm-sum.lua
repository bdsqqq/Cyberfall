local function rng(t, i) local lo, hi = 1e9, -1e9; for _, v in ipairs(t) do local x = v[i]; if x < lo then lo = x end; if x > hi then hi = x end end; return hi - lo end
local function leglen(t) local lo, hi = 1e9, -1e9; for _, v in ipairs(t) do local d = math.sqrt(v[1]^2 + v[2]^2 + v[3]^2); if d < lo then lo = d end; if d > hi then hi = d end end; return lo, hi end
local function side(name, t)
  if #t == 0 then return name .. ": no frames" end
  local lo, hi = leglen(t)
  return string.format("%s range fwd=%.2f right=%.2f up=%.2f | hip-to-foot %.2f..%.2f", name, rng(t,1), rng(t,2), rng(t,3), lo, hi)
end
return string.format("frames=%d  %s  ||  %s", FM.n, side("L", FM.lf), side("R", FM.rf))
