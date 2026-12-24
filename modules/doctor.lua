-- ~/.config/rune/modules/doctor.lua
local M = {}

local function print_report(core)
  local r = core.doctor_report()
  local lines = {
    "--- Rune UI Doctor ---",
    "config_root:  " .. tostring(r.config_root),
    "game:         " .. tostring(r.game),
    "character:    " .. tostring(r.character),
    "adapter:      " .. tostring(r.adapter),
    "profile_dir:  " .. tostring(r.profile_dir),
    "capabilities: " .. tostring(r.capabilities),
    "gmcp_keys:    " .. tostring(r.gmcp_keys),
  }
  for _, line in ipairs(lines) do
    rune.pane.write("events", line)
  end
end

function M.init(core)
  if rune and rune.alias and type(rune.alias.exact) == "function" then
    rune.alias.exact("ui doctor", function() print_report(core) end)
    rune.alias.exact("/ui doctor", function() print_report(core) end)
  end
end

return M