local fails, n, pass = {}, #ANAT_LOG, 0
for _, l in ipairs(ANAT_LOG) do
  if l:find("^ANAT PASS") then pass = pass + 1
  else
    local inner = l:match("%[(.-)%]") or l
    for item in inner:gmatch("[^;]+") do local k = item:match("^%s*(%S+)") ; fails[k] = (fails[k] or 0) + 1 end
  end
end
local o = {}
for k, v in pairs(fails) do o[#o+1] = k .. "x" .. v end
table.sort(o)
return string.format("samples=%d pass=%d fails: %s", n, pass, table.concat(o, " "))
