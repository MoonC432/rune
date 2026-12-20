-- ~/.config/rune/modules/core.lua
local M = {}

local state = {
  game = nil,
  character = nil,
  sync_flags = { time = false, saff = false },
  listeners = {},
}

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

local function sanitize_seg(s)
  if type(s) ~= "string" then return nil end
  local out = s:match("^%s*(.-)%s*$"):lower():gsub("[^%w._-]", "_")
  out = out:gsub("%.%.+", "_")
  return out ~= "" and out or nil
end

local function resolve_config_dir(core)
  if rune and type(rune.config_dir) == "string" and rune.config_dir ~= "" then
    return rune.config_dir
  end
  if core and type(core.config_dir) == "string" and core.config_dir ~= "" then
    return core.config_dir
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


local function ensure_dir(dir)
  if not dir or dir == "" then return false end
  if rune and rune.fs and type(rune.fs.mkdir_p) == "function" then
    local ok, res = pcall(rune.fs.mkdir_p, dir)
    return ok and (res ~= false)
  end

  local sep = path_sep()
  local cmd
  if sep == "\\" then
    local safe = dir:gsub('"', "")
    cmd = string.format('cmd /c if not exist "%s" mkdir "%s"', safe, safe)
  else
    cmd = "mkdir -p '" .. dir:gsub("'", "'\\''") .. "'"
  end
  local ok, _, code = pcall(os.execute, cmd)
  if not ok then return false end
  if type(code) == "number" then return code == 0 end
  return true
end

local function notify_identity()
  if state.game and state.character then
    for _, fn in ipairs(state.listeners) do
      pcall(fn, state.game, state.character)
    end
  end
end

function M.sanitize_key(val)
  return sanitize_seg(val)
end

-- Auto-detect world name from Rune's session/globals (never defaults to "default")
function M.detect_game(fallback_game)
  local raw = (rune and type(rune.profile) == "string" and rune.profile)
    or (rune and type(rune.world) == "string" and rune.world)
    or os.getenv("RUNE_GAME")
    or fallback_game
    or state.game
    or M.default_game

  if type(raw) == "string" and raw:lower():find("aard", 1, true) then
    raw = "aardwolf"
  end

  local next_game = sanitize_seg(raw)
  if next_game and next_game ~= state.game then
    state.game = next_game
    notify_identity()
  end
  return state.game
end

function M.detect_character()
  if state.character then return state.character end

  -- 1. Check Rune's session store (survives /reload!)
  if rune and rune.session and type(rune.session.get) == "function" then
    local ok, cached = pcall(rune.session.get, "char_name")
    if ok and type(cached) == "string" and cached ~= "" then
      M.set_character(cached)
      return state.character
    end
  end

  -- 2. Check cached GMCP packets if available
  if rune and rune.gmcp and type(rune.gmcp.get) == "function" then
    for _, pkg in ipairs({ "Char.Base", "char.base", "Char.Status", "char.status" }) do
      local ok, data = pcall(rune.gmcp.get, pkg)
      if ok and type(data) == "table" and data.name then
        M.set_character(data.name)
        return state.character
      end
    end
  end

  return state.character
end

function M.set_character(name)
  local key = sanitize_seg(name)
  if not key then return false end
  if rune and rune.session and type(rune.session.set) == "function" then
    pcall(rune.session.set, "char_name", key)
  end
  if key == state.character then return false end
  state.character = key
  notify_identity()
  return true
end


function M.set_game(game)
  return M.detect_game(game)
end


function M.get_game()
  return state.game
end

function M.get_character()
  return state.character
end

function M.has_identity()
  return state.game ~= nil and state.character ~= nil
end

function M.config_root()
  return resolve_config_dir(M)
end

-- Returns profiles/<world>/<character> (or nil if world/character isn't known yet)
function M.profile_dir(character, create)
  M.detect_game()
  local char_key = sanitize_seg(character) or state.character
  if not state.game or not char_key then
    return nil
  end
  local root = resolve_config_dir(M)
  local dir = join_path(root, "profiles", state.game, char_key)
  if create then
    ensure_dir(dir)
  end
  return dir
end

function M.on_identity_change(fn)
  table.insert(state.listeners, fn)
end

function M.is_prompt_line(clean)
  return clean:find("hp ", 1, true) and clean:find("tnl]", 1, true)
end

function M.is_connected()
  return not (rune and rune.is_connected) or rune.is_connected()
end

function M.set_sync_flag(key, val)
  state.sync_flags[key] = (val == nil) and true or (not not val)
end

function M.consume_sync_flag(key)
  local v = state.sync_flags[key]
  state.sync_flags[key] = false
  return v
end

function M.sync_on_connect()
  if not M.is_connected() then return end
  M.set_sync_flag("time", true)
  rune.send("time")
  M.set_sync_flag("saff", true)
  rune.send("saff")
end

function M.gauge(cur, max, width, color_fn)
  local pct = (max and max > 0) and math.max(0, math.min(1, cur / max)) or 0
  local filled = math.floor(pct * width + 0.5)
  local bar = string.rep("█", filled) .. string.rep("░", width - filled)
  return type(color_fn) == "function" and color_fn(bar) or bar
end

return M
