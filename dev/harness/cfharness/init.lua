-- cfharness: the test rig's remote console and log tap. DEV ONLY (z2e), never shipped with the mod.
--  * every 0.25 s: if cmd.lua's first line ("-- id: N") has a new N, run the file; write "N<TAB>OK result" or
--    "N<TAB>ERR message" to out.txt. No overlay, no keyboard.
--  * every 0.25 s: drain Cyberfall's CFEV ring buffer (needs Cyberfall.liveLog, see cyberfall-harness.yaml) and
--    append the lines to cfev-live.log in this folder, so a run can be read while the game is still going.
local lastId = nil
local clock = 0.0
local sys = nil

local function readAll(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local function drain()
  if not sys then
    local ok, s = pcall(function() return Game.GetScriptableSystemsContainer():Get("CyberfallSystem") end)
    if not ok or not s then return end
    sys = s
  end
  local ok, lines = pcall(function() return sys:DrainLines() end)
  if not ok or not lines or #lines == 0 then return end
  local f = io.open("cfev-live.log", "a")
  if not f then return end
  for _, l in ipairs(lines) do f:write(l, "\n") end
  f:close()
end

registerForEvent("onUpdate", function(dt)
  if CF_TICK then -- per-frame hook the experiments set from cmd.lua; errors are counted (CF_TICK_ERR, CF_TICK_ERR1), not hidden
    local ok, err = pcall(CF_TICK, dt)
    if not ok then CF_TICK_ERR = (CF_TICK_ERR or 0) + 1; CF_TICK_ERR1 = CF_TICK_ERR1 or tostring(err) end
  end
  clock = clock + dt
  if clock < 0.25 then return end
  clock = 0.0
  drain()
  local src = readAll("cmd.lua")
  if not src then return end
  local id = src:match("^%-%- id: (%S+)")
  if not id or id == lastId then return end
  lastId = id
  local chunk, err = loadstring(src)
  local out
  if not chunk then
    out = "ERR parse: " .. tostring(err)
  else
    local ok, res = pcall(chunk)
    out = ok and ("OK " .. tostring(res)) or ("ERR " .. tostring(res))
  end
  local f = io.open("out.txt", "w")
  if f then f:write(id .. "\t" .. out .. "\n") f:close() end
end)

registerForEvent("onInit", function()
  sys = nil
  local f = io.open("out.txt", "w")
  if f then f:write("boot\tOK harness loaded\n") f:close() end
end)

registerForEvent("onShutdown", function() sys = nil end)
