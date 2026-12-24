-- ~/.config/rune/init.lua
-- Thin bootstrapper: sets module path, clears cached modules on /reload,
-- loads the active game adapter, applies capability-aware layout, and boots modules.
local layout = require("modules.layout")
local core = require("modules.core")

local function path_sep()
  local sep = package.config and package.config:sub(1, 1)
  return (sep == "/" or sep == "\\") and sep or "/"
end

local function join_path(...)
  local sep = path_sep()
  local parts = {}
  for i = 1, select("#", ...) do
    local p = select(i, ...)
    if p and p ~= "" then
      p = tostring(p):gsub("[/\\]+$", "")
      if i > 1 then p = p:gsub("^[/\\]+", "") end
      table.insert(parts, p)
    end
  end
  return table.concat(parts, sep)
end

local function resolve_config_dir()
  if rune and type(rune.config_dir) == "string" and rune.config_dir ~= "" then
    return rune.config_dir
  end
  local env = os.getenv("RUNE_CONFIG_DIR")
  if env and env ~= "" then return env end
  if path_sep() == "\\" then
    local appdata = os.getenv("APPDATA") or os.getenv("USERPROFILE") or "."
    return join_path(appdata, "rune")
  end
  local xdg = os.getenv("XDG_CONFIG_HOME")
  if xdg and xdg ~= "" then return join_path(xdg, "rune") end
  local home = os.getenv("HOME") or os.getenv("USERPROFILE") or "."
  return join_path(home, ".config", "rune")
end

local config_dir = resolve_config_dir()
package.path = table.concat({
  config_dir .. "/?.lua",
  config_dir .. "/?/init.lua",
  config_dir .. "/worlds/?/?.lua",
  config_dir .. "/worlds/?/init.lua",
  package.path,
}, ";")

-- Ensure /reload picks up edits across modules, worlds, and profiles
for name in pairs(package.loaded) do
  if name == "aardwolf"
    or name:match("^modules%.")
    or name:match("^worlds%.")
    or name:match("^profiles%.")
  then
    package.loaded[name] = nil
  end
end

core.config_dir = config_dir

local raw_game = (rune and type(rune.profile) == "string" and rune.profile)
  or (rune and type(rune.world) == "string" and rune.world)
  or os.getenv("RUNE_GAME")
  or "aardwolf"

local game_id = core.load_adapter(raw_game) or core.sanitize_key(raw_game) or "aardwolf"
core.default_game = game_id
core.set_game(game_id)

if rune and rune.config and type(rune.config.set) == "function" then
  pcall(rune.config.set, "mouse", true)
end


local layout_opts = {
  left_size = 62,
  map_row_size = 24,
  map_size = 32,
  events_size = 5,
  events_expanded_size = 18,
  right_size = 34,
  group_size = 14,
  toggles = {
    f1 = { "chat", "map", "roomchars" },
    f2 = { "affects" },
    f3 = { "events" },
    f4 = { "group" },
  },
}

if core and type(core.load_profile_table) == "function" then
  local ok, profile_layout = pcall(core.load_profile_table, "layout")
  if ok and type(profile_layout) == "table" then
    for k, v in pairs(profile_layout) do
      layout_opts[k] = v
    end
  end
end

layout.apply(core, layout_opts)

local module_names = {
  "modules.map",
  "modules.room",
  "modules.chat",
  "modules.events",
  "modules.status",
  "modules.navigation",
  "modules.quickslots",
  "modules.affects",
  "modules.group",
  "modules.showmap",
  "modules.doctor",
}

for _, mod_name in ipairs(module_names) do
  local ok, mod = pcall(require, mod_name)
  if ok and type(mod) == "table" and type(mod.init) == "function" then
    local mod_ok, err = pcall(mod.init, core)
    if not mod_ok then
      rune.pane.write("events", "[ui] " .. mod_name .. " init error: " .. tostring(err))
    end
  end
end

local adapter = core.get_adapter()
if adapter and type(adapter.init) == "function" then
  adapter.init(core)
else
  -- Fallback to legacy worlds/<game>/<game>.lua if adapter.lua isn't present yet
  local ok = pcall(require, "worlds." .. game_id .. "." .. game_id)
  if not ok then
    pcall(require, game_id)
  end
end

if core.is_connected() then
  core.sync_on_connect()
end