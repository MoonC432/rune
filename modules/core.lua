-- ~/.config/rune/modules/core.lua
local M = {}

local state = {
  game = nil,
  character = nil,
  sync_flags = {},
  listeners = {},
  bus = {},
  capabilities = {},
  adapter = nil,
  manifest = nil,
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

-- Event Bus
function M.on(event, fn)
  if type(event) ~= "string" or type(fn) ~= "function" then return end
  state.bus[event] = state.bus[event] or {}
  table.insert(state.bus[event], fn)
end

function M.emit(event, ...)
  local handlers = state.bus[event]
  if not handlers then return end
  for _, fn in ipairs(handlers) do
    pcall(fn, ...)
  end
end

-- Capabilities
function M.set_capabilities(caps)
  state.capabilities = {}
  if type(caps) ~= "table" then return end
  for k, v in pairs(caps) do
    if type(k) == "number" then
      state.capabilities[tostring(v)] = true
    else
      state.capabilities[tostring(k)] = not not v
    end
  end
  M.emit("capabilities:changed", state.capabilities)
end

function M.has_capability(name)
  if next(state.capabilities) == nil then return true end
  return state.capabilities[name] == true
end

function M.get_capabilities()
  return state.capabilities
end

-- Adapter Discovery & Registry
function M.load_adapter(raw_name)
  local root = resolve_config_dir(M)
  local worlds_dir = join_path(root, "worlds")
  local candidate = sanitize_seg(raw_name)
  local chosen_id = candidate

  local list_cmd = (path_sep() == "\\")
    and ('dir /b /ad "' .. worlds_dir:gsub('"', "") .. '" 2>nul')
    or ("ls -1 '" .. worlds_dir:gsub("'", "'\\''") .. "' 2>/dev/null")

  local pipe = io.popen(list_cmd)
  if pipe then
    for entry in pipe:lines() do
      local dir_id = sanitize_seg(entry)
      if dir_id and dir_id:sub(1, 1) ~= "_" then
        local manifest_path = join_path(worlds_dir, dir_id, "manifest.lua")
        local chunk = loadfile(manifest_path)
        if chunk then
          local ok, manifest = pcall(chunk)
          if ok and type(manifest) == "table" then
            local matched = (manifest.id == candidate)
              or (type(manifest.match) == "function" and pcall(manifest.match, raw_name) and manifest.match(raw_name))
            if matched then
              chosen_id = manifest.id or dir_id
              state.manifest = manifest
              if manifest.capabilities then
                M.set_capabilities(manifest.capabilities)
              end
              break
            end
          end
        end
      end
    end
    pipe:close()
  end

  if chosen_id then
    local adapter_path = join_path(worlds_dir, chosen_id, "adapter.lua")
    local chunk = loadfile(adapter_path)
    if chunk then
      local ok, adapter = pcall(chunk)
      if ok and type(adapter) == "table" then
        state.adapter = adapter
      end
    end
  end

  return chosen_id
end

function M.get_adapter()
  return state.adapter
end

-- Identity Detection
function M.detect_game(fallback_game)
  local raw = (rune and type(rune.profile) == "string" and rune.profile)
    or (rune and type(rune.world) == "string" and rune.world)
    or os.getenv("RUNE_GAME")
    or fallback_game
    or state.game
    or M.default_game

  local next_game = sanitize_seg(raw)
  if next_game and next_game ~= state.game then
    state.game = next_game
    notify_identity()
  end
  return state.game
end

function M.detect_character()
  if state.character then return state.character end

  if rune and rune.session and type(rune.session.get) == "function" then
    local ok, cached = pcall(rune.session.get, "char_name")
    if ok and type(cached) == "string" and cached ~= "" then
      M.set_character(cached)
      return state.character
    end
  end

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

function M.state_file(name)
  local root = resolve_config_dir(M)
  local game_key = state.game or M.detect_game() or "default"
  local dir = join_path(root, "state", game_key)
  ensure_dir(dir)
  return join_path(dir, tostring(name) .. ".lua")
end

function M.on_identity_change(fn)
  table.insert(state.listeners, fn)
end

function M.is_prompt_line(clean)
  if state.adapter and type(state.adapter.is_prompt_line) == "function" then
    return state.adapter.is_prompt_line(clean)
  end
  return false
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
  if state.adapter and type(state.adapter.sync_on_connect) == "function" then
    state.adapter.sync_on_connect(M)
  end
end

function M.gauge(cur, max, width, color_fn)
  local pct = (max and max > 0) and math.max(0, math.min(1, cur / max)) or 0
  local filled = math.floor(pct * width + 0.5)
  local bar = string.rep("█", filled) .. string.rep("░", width - filled)
  return type(color_fn) == "function" and color_fn(bar) or bar
end

local function deep_merge(base, override)
  local out = {}
  if type(base) == "table" then
    for k, v in pairs(base) do out[k] = v end
  end
  if type(override) == "table" then
    for k, v in pairs(override) do
      if type(v) == "table" and type(out[k]) == "table" then
        out[k] = deep_merge(out[k], v)
      else
        out[k] = v
      end
    end
  end
  return out
end

local function load_lua_table(path)
  if not path or path == "" or type(path) ~= "string" then return nil end
  local chunk = loadfile(path)
  if not chunk then return nil end
  local ok, data = pcall(chunk)
  if ok and type(data) == "table" then return data end
  return nil
end

-- Merges profiles/<game>/_default/<file>.lua -> profiles/<game>/<char>/<file>.lua
function M.load_profile_table(name, character)
  local root = resolve_config_dir(M)
  local game_key = state.game or M.detect_game()
  if not game_key then return {} end

  local char_key = sanitize_seg(character) or state.character
  local merged = {}

  local default_path = join_path(root, "profiles", game_key, "_default", name .. ".lua")
  merged = deep_merge(merged, load_lua_table(default_path))

  if char_key then
    local char_path = join_path(root, "profiles", game_key, char_key, name .. ".lua")
    merged = deep_merge(merged, load_lua_table(char_path))
  end

  return merged
end

function M.doctor_report()
  local caps = {}
  for k, v in pairs(state.capabilities or {}) do
    if v then table.insert(caps, k) end
  end
  table.sort(caps)

  local gmcp_keys = {}
  if rune and rune.gmcp and type(rune.gmcp.keys) == "function" then
    local ok, keys = pcall(rune.gmcp.keys)
    if ok and type(keys) == "table" then gmcp_keys = keys end
  end

  return {
    config_root = resolve_config_dir(M),
    game = state.game or "(none)",
    character = state.character or "(none)",
    adapter = state.adapter and (state.manifest and state.manifest.id or "loaded") or "(fallback/none)",
    profile_dir = M.profile_dir(state.character, false) or "(unresolved)",
    capabilities = #caps > 0 and table.concat(caps, ", ") or "(all/default)",
    gmcp_keys = #gmcp_keys > 0 and table.concat(gmcp_keys, ", ") or "(unavailable)",
  }
end

return M