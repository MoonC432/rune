-- ~/.config/rune/modules/affects.lua
local M = {}


local affects = {}          -- [name] = { name = string, id = string|nil, expires_at = number|nil, permanent = boolean }
local pending_saff = nil    -- buffered during a `saff` block so partial lines never corrupt state
local id_to_name = {}       -- [id_str] = spell_name
local passive_mods = {}
local capturing_mods = false
local gag_saff_block = false
local last_frame = nil
local ticker_started = false
local ticker_started = false
local ticker_gen = 0




local function trim(s)
  return (tostring(s or ""):match("^%s*(.-)%s*$"))
end

local function load_id_cache(core)
  if not (core and core.state_file) then return end
  local chunk = loadfile(core.state_file("affects_names"))
  if not chunk then return end
  local ok, data = pcall(chunk)
  if ok and type(data) == "table" then
    for k, v in pairs(data) do
      if type(v) == "string" and v ~= "" then
        id_to_name[tostring(k)] = v
      end
    end
  end
end



local function save_id_cache(core)
  if not (core and core.state_file) then return end
  local fh = io.open(core.state_file("affects_names"), "w")
  if not fh then return end
  fh:write("return {\n")
  for k, v in pairs(id_to_name) do
    fh:write(string.format("  [%q] = %q,\n", tostring(k), tostring(v)))
  end
  fh:write("}\n")
  fh:close()
end



local pending_spellup_sync = false

local function format_exact(entry, now)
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

local function parse_duration_seconds(raw)
  local s = trim(raw):lower()
  if s == "" then return nil, false end
  if s:find("perm", 1, true) then return nil, true end

  -- Handle HH:MM:SS and MM:SS from `saff`
  local h, m, sec = s:match("^(%d+):(%d+):(%d+)$")
  if h then
    return (tonumber(h) * 3600) + (tonumber(m) * 60) + tonumber(sec), false
  end
  m, sec = s:match("^(%d+):(%d+)$")
  if m then
    return (tonumber(m) * 60) + tonumber(sec), false
  end

  local total = 0
  local found = false
  for num, unit in s:gmatch("(%d+)%s*([smhd])") do
    found = true
    local n = tonumber(num) or 0
    if unit == "s" then total = total + n
    elseif unit == "m" then total = total + (n * 60)
    elseif unit == "h" then total = total + (n * 3600)
    elseif unit == "d" then total = total + (n * 86400)
    end
  end
  if found then return total, false end

  -- Bare numbers from `{affon}` are seconds, not minutes
  local bare = tonumber(s:match("^(%d+)"))
  if bare and bare > 0 then
    return bare, false
  end
  return nil, false
end

local function parse_affon_duration(raw)
  local s = trim(raw)
  if s == "" then return nil, false end
  if s:lower():find("perm", 1, true) then return nil, true end

  local secs = tonumber(s:match("^(%d+)"))
  if secs and secs > 0 then
    return secs, false
  end
  return nil, false
end

local function build_entry(core, raw_name, raw_dur, now)
  local token = trim(raw_name)
  if token == "" then return nil, nil end

  local id = token:match("^%d+$") and token or nil
  local name = id_to_name[token] or token
  local secs, is_perm = parse_duration_seconds(raw_dur)

  return name, {
    name = name,
    id = id,
    permanent = is_perm,
    expires_at = (not is_perm and secs and secs > 0) and (now + secs) or nil,
  }
end

local function prune_expired(now)
  for key, entry in pairs(affects) do
    if not entry.permanent and entry.expires_at and entry.expires_at <= now then
      affects[key] = nil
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
      local dur = format_exact(entry, now)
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
      table.insert(lines, rune.style.cyan(string.format(" %-18s %s", name, passive_mods[name])))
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




function M.init(core)
  load_id_cache(core)

  rune.trigger.regex("^\\{affon\\}([^,]+)(?:,(.*))?$", function(m)
    local now = os.time()
    local name, entry = build_entry(core, m[1], m[2], now)
    if name and entry then
      affects[name] = entry
      render(true)
    end
    return false
  end, { name = "aard-affon" })

  rune.trigger.regex("^\\{affoff\\}(.+)$", function(m)
    local token = trim(m[1])
    affects[token] = nil
    if id_to_name[token] then affects[id_to_name[token]] = nil end
    render(true)
    return false
  end, { name = "aard-affoff" })

  rune.trigger.regex("^You have the following skill/spell modifiers:", function()
    capturing_mods = true
    passive_mods = {}
  end, { name = "aard-aff-mods-start" })

  rune.trigger.regex("^\\s*([A-Za-z' -]+?)\\s+:\\s*([+-]?\\d+)\\s*$", function(m)
    if not capturing_mods then return end
    passive_mods[trim(m[1])] = trim(m[2])
    render(true)
  end, { name = "aard-aff-mods-line" })

  rune.trigger.regex("^\\{sfail\\}", function()
    return false
  end, { name = "aard-gag-sfail" })

  rune.trigger.regex("^You are affected by the following:", function()
    capturing_mods = false
    pending_saff = {}
    if core and core.consume_sync_flag and core.consume_sync_flag("saff") then
      gag_saff_block = true
    end
    if gag_saff_block then return false end
  end, { name = "aard-saff-header" })

  rune.trigger.regex("^(?:Spell|Skill)\\s*:\\s*(.+?)\\s*\\(([^)]+)\\)", function(m)
    local now = os.time()
    local name, entry = build_entry(core, m[1], m[2], now)
    if name and entry then
      if pending_saff then
        pending_saff[name] = entry
      else
        affects[name] = entry
        render(true)
      end
    end
    if gag_saff_block then return false end
  end, { name = "aard-saff-line" })

  rune.trigger.regex("^You are affected by \\d+ skills? and \\d+ spells?\\.", function()
    capturing_mods = false
    if pending_saff then
      affects = pending_saff
      pending_saff = nil
    end
    render(true)
    local was_gagged = gag_saff_block
    gag_saff_block = false
    if was_gagged then return false end
  end, { name = "aard-saff-footer" })

  rune.trigger.regex("^You are not affected by any skills or spells\\.", function()
    capturing_mods = false
    pending_saff = nil
    affects = {}
    render(true)
    local was_gagged = gag_saff_block
    gag_saff_block = false
    if was_gagged then return false end
  end, { name = "aard-saff-empty" })

  rune.trigger.regex("^\\{affon\\}([^,]+)(?:,(.*))?$", function(m)
  local id_or_name = trim(m[1])
  local dur_raw = trim(m[2] or "")
  local name = id_to_name[id_or_name] or id_or_name
  local secs, is_perm = parse_affon_duration(dur_raw)

  -- Skip creating a bogus 10-hour numeric entry if the ID isn't mapped yet
  if name:match("^%d+$") and not id_to_name[name] then
    return false
  end

  local now = os.time()
  affects[name] = {
    name = name,
    id = id_or_name:match("^%d+$") and id_or_name or nil,
    permanent = is_perm,
    expires_at = (not is_perm and secs and secs > 0) and (now + secs) or nil,
  }
  render(true)
  return false
end, { name = "aard-affon" })

-- Optional: after `spellup` queues spells, do one silent saff once the queue drains
rune.trigger.regex("^Queueing (?:spell|skill) : ", function()
  pending_spellup_sync = true
end, { name = "aard-spellup-queued" })

rune.trigger.regex("^\\[(?:\\*Time to VOTE\\*\\].*)?>\\s*$", function()
  if pending_spellup_sync and core and core.is_connected and core.is_connected() then
    pending_spellup_sync = false
    gag_saff_block = true
    rune.send("saff")
  end
end, { name = "aard-spellup-saff-sync" })

  render(true)
  start_ticker()
end

return M