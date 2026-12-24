-- ~/.config/rune/worlds/_template/adapter.lua
local M = {}

function M.is_prompt_line(_)
  return false
end

function M.sync_on_connect(_)
end

function M.init(core)
  core.emit("status:bars", {
    { id = "hp", label = "HP", cur = 100, max = 100, width = 10, style = "hp" },
  })
end

return M