local o = {}
for i = 1, FM.n, 3 do
  local l, r = FM.lf[i], FM.rf[i]
  o[#o+1] = string.format("%d L(%.2f,%.2f,%.2f |%.2f|) R(%.2f,%.2f,%.2f |%.2f|)", i, l[1], l[2], l[3], math.sqrt(l[1]^2+l[2]^2+l[3]^2), r[1], r[2], r[3], math.sqrt(r[1]^2+r[2]^2+r[3]^2))
end
return table.concat(o, "\n")
