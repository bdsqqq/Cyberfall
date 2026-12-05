ANAT_LOG = {}; ANAT_N = 0
CF_TICK = function(dt)
  ANAT_N = ANAT_N + 1
  if ANAT_N % 6 ~= 0 then return end
  local ok, r = pcall(CF_ANAT, -0.83, 0.56)
  ANAT_LOG[#ANAT_LOG+1] = ok and r or ("ERR "..tostring(r))
end
return "anat tap on"
