-- ~/.config/rune/modules/affects.lua
-- Generic active affects / buffs / modifiers pane.

local M = {}

local affects = {}      -- [name] = { name, expires_at, permanent }
local passive_mods = {} -- [name] = value
local last_frame = nil
local ticker_started = false
local ticker_gen = 0

local function format_remaining(entry, now)
  if entry.permanent then return "perm" end
  if not entry.expires_at then return "" end
  local rem = entry.expires_at - now
  if rem <= 0 then return nil end

  if rem >= 3600 then
    local h = math.floor(rem / 3600)
    local m = math.floor((rem % 3600) / 60)
    local s = rem % 60
    return string.format("%d:%02d:%02d", h, m, s)
  end

  local m = math.floor(rem / 60)
  local s = rem % 60
  return string.format("%02d:%02d", m, s)
end

local function prune_expired(now)
  for k, entry in pairs(affects) do
    if not entry.permanent and entry.expires_at and entry.expires_at <= now then
      affects[k] = nil
    end
  end
end

local function render(force)
  local now = os.time()
  prune_expired(now)

  local lines = {}
  local keys = {}
  for k in pairs(affects) do table.insert(keys, k) end
  table.sort(keys, function(a, b)
    return (affects[a].name or a) < (affects[b].name or b)
  end)

  if #keys == 0 then
    table.insert(lines, rune.style.yellow(" (No active buffs)"))
  else
    for _, k in ipairs(keys) do
      local entry = affects[k]
      local dur = format_remaining(entry, now)
      if dur ~= nil then
        local rem_sec = (entry.expires_at and not entry.permanent) and (entry.expires_at - now) or nil
        local text = dur ~= "" and string.format(" %-18s %s", entry.name, dur) or (" " .. entry.name)
        if rem_sec and rem_sec <= 120 then
          table.insert(lines, rune.style.bold(rune.style.red(text)))
        else
          table.insert(lines, rune.style.green(text))
        end
      end
    end
  end

  local mods = {}
  for name in pairs(passive_mods) do table.insert(mods, name) end
  if #mods > 0 then
    table.sort(mods)
    table.insert(lines, " --------------------")
    for _, name in ipairs(mods) do
      table.insert(lines, rune.style.cyan(string.format(" %-18s %s", name, tostring(passive_mods[name]))))
    end
  end

  local frame = table.concat(lines, "\n")
  if not force and frame == last_frame then return end
  last_frame = frame

  rune.pane.clear("affects")
  for _, line in ipairs(lines) do
    rune.pane.write("affects", line)
  end
end

local function start_ticker()
  if ticker_started then return end
  ticker_started = true
  ticker_gen = ticker_gen + 1
  local gen = ticker_gen

  local tick = function()
    if gen ~= ticker_gen then return end
    if next(affects) ~= nil then
      render(false)
    end
  end

  if rune.timer and rune.timer.every then
    rune.timer.every(1, tick)
  elseif rune.timer and rune.timer.repeat_timer then
    rune.timer.repeat_timer(1, tick)
  end
end

local function normalize_entry(item, now)
  if type(item) ~= "table" or not item.name then return nil end
  local dur_sec = tonumber(item.duration_sec)
  return {
    name = tostring(item.name),
    permanent = item.permanent == true,
    expires_at = item.expires_at or ((dur_sec and dur_sec > 0) and (now + dur_sec) or nil),
  }
end

function M.init(core)
  core.on("affects:set", function(list)
    local now = os.time()
    affects = {}
    if type(list) == "table" then
      for _, item in ipairs(list) do
        local entry = normalize_entry(item, now)
        if entry then affects[entry.name] = entry end
      end
    end
    render(true)
  end)

  core.on("affects:add", function(item)
    local entry = normalize_entry(item, os.time())
    if entry then
      affects[entry.name] = entry
      render(true)
    end
  end)

  core.on("affects:remove", function(name)
    if type(name) == "string" and name ~= "" then
      affects[name] = nil
      render(true)
    end
  end)

  core.on("affects:clear", function()
    affects = {}
    render(true)
  end)

  core.on("affects:mods", function(mods)
    passive_mods = type(mods) == "table" and mods or {}
    render(true)
  end)

  render(true)
  start_ticker()
end

return M