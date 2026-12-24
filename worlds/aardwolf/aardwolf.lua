-- ~/.config/rune/aardwolf.lua
-- Thin game entrypoint: sets game context and loads isolated modules.

local config_dir = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/rune"
package.path = config_dir .. "/?.lua;" .. config_dir .. "/?/init.lua;" .. package.path

local core = require("modules.core")
core.set_game("aardwolf")

rune.gmcp.subscribe("Char")
rune.gmcp.subscribe("Comm")
rune.gmcp.subscribe("Room")
rune.gmcp.subscribe("Group")

local modules = {
  "modules.map",
  "modules.room",
  "modules.chat",
  "modules.events",
  "modules.status",
  "modules.navigation",
  "modules.quickslots",
  "modules.affects",
  "modules.group",
  "modules.showmap"
}

for _, mod_name in ipairs(modules) do
  local mod = require(mod_name)
  if type(mod.init) == "function" then
    mod.init(core)
  end
end

-- One-time auto-sync on load if already connected
if rune.is_connected and rune.is_connected() then
  core.sync_on_connect()
end