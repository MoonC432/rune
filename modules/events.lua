-- ~/.config/rune/modules/events.lua
local M = {}

function M.init(core)
  core.on("events:push", function(line)
    if type(line) == "string" and line ~= "" then
      rune.pane.write("events", line)
    end
  end)
end

return M