QM = {}
function QM.mul(a, b) return { r = a.r*b.r - a.i*b.i - a.j*b.j - a.k*b.k, i = a.r*b.i + a.i*b.r + a.j*b.k - a.k*b.j, j = a.r*b.j - a.i*b.k + a.j*b.r + a.k*b.i, k = a.r*b.k + a.i*b.j - a.j*b.i + a.k*b.r } end
function QM.conj(a) return { r = a.r, i = -a.i, j = -a.j, k = -a.k } end
function QM.q(o) return { r = o.r, i = o.i, j = o.j, k = o.k } end
function QM.axis(o, vx, vy, vz)
  local ux, uy, uz, s = o.i, o.j, o.k, o.r
  local cx, cy, cz = uy*vz-uz*vy, uz*vx-ux*vz, ux*vy-uy*vx
  local dx, dy, dz = uy*cz-uz*cy, uz*cx-ux*cz, ux*cy-uy*cx
  return vx+2*(s*cx+dx), vy+2*(s*cy+dy), vz+2*(s*cz+dz)
end
return "qmath loaded"
