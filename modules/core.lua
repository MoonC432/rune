local M = {}

local state = {
  game = "default",
  character = "default",
  loaded_path = nil,
  sync_flags = { time = false, saff = false },
  listeners = {},
}

function M.sanitize_key(val, fallback)
  if type(val) ~= "string" then return fallback end
  local s = val:match("^%s*(.-)%s*$"):lower():gsub("[^%w_-]", "_")
  return s ~= "" and s or fallback
end

function M.set_game(game)
  local env_game = os.getenv("RUNE_GAME")
  local raw = (rune and (rune.profile or rune.world or rune.game)) or env_game or game
  state.game = M.sanitize_key(raw, "default")
end

function M.get_game()
  return state.game
end

function M.get_character()
  return state.character
end

function M.state_dir(sub)
  local base = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config"))
    .. "/rune/" .. sub .. "/" .. state.game
  os.execute(string.format("mkdir -p %q", base))
  return base
end

function M.state_file(sub, name)
  local key = M.sanitize_key(name or state.character, "default")
  return string.format("%s/%s.lua", M.state_dir(sub), key)
end

function M.on_identity_change(fn)
  table.insert(state.listeners, fn)
end

function M.set_character(name)
  local key = M.sanitize_key(name, "")
  if key == "" or key == state.character then return false end
  state.character = key
  for _, fn in ipairs(state.listeners) do
    pcall(fn, state.game, state.character)
  end
  return true
end

function M.is_prompt_line(clean)
  return clean:find("hp ", 1, true) and clean:find("tnl]", 1, true)
end

function M.is_connected()
  return not (rune.is_connected) or rune.is_connected()
end

function M.consume_sync_flag(key)
  local v = state.sync_flags[key]
  state.sync_flags[key] = false
  return v
end

function M.sync_on_connect()
  if not M.is_connected() then return end
  state.sync_flags.time = true
  rune.send("time")
  state.sync_flags.saff = true
  rune.send("saff")
end

function M.gauge(cur, max, width, color_fn)
  local pct = (max and max > 0) and math.max(0, math.min(1, cur / max)) or 0
  local filled = math.floor(pct * width + 0.5)
  local bar = string.rep("█", filled) .. string.rep("░", width - filled)
  return type(color_fn) == "function" and color_fn(bar) or bar
end

return M