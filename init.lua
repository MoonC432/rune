-- ~/.config/rune/init.lua
-- Thin bootstrapper: sets module path, clears cached modules on /reload,
-- applies a reusable layout, and delegates to the active game entrypoint.

local config_dir = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/rune"
package.path = config_dir .. "/?.lua;" .. config_dir .. "/?/init.lua;" .. package.path

-- Ensure /reload picks up edits inside modules/
for name in pairs(package.loaded) do
  if name == "aardwolf" or name:match("^modules%.") then
    package.loaded[name] = nil
  end
end

local game = (os.getenv("RUNE_GAME") or "aardwolf"):lower():gsub("[^%w_-]", "_")
local core = require("modules.core")
core.default_game = game
core.set_game(game)

rune.config.set("mouse", true)

local layout = require("modules.layout")
layout.apply(core, {
  left_size = 62,
  map_row_size = 24,
  map_size = 32,
  events_size = 5,
  right_size = 34,
  group_size = 14,
  toggles = {
    f1 = { "chat", "map", "roomchars" },
    f2 = { "affects", "group" },
    f3 = { "events" },
    f4 = { "group" },
  },
})

require(game)