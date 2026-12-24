-- ~/.config/rune/worlds/aardwolf/adapter.lua
local M = {}

local vitals = {
  hp = 0, maxhp = 0,
  mana = 0, maxmana = 0,
  moves = 0, maxmoves = 0,
  tnl = 0, qt = 0,
  hunger = 100, thirst = 100,
  mud_time = "Time: ?",
  enemy = "", enemypct = 0,
}

local affects = {}
local passive_mods = {}
local id_to_name = {}
local pending_saff = nil
local capturing_mods = false
local gag_saff_block = false
local pending_spellup_sync = false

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

local function parse_duration_seconds(raw)
  local s = trim(raw):lower()
  if s == "" then return nil, false end
  if s:find("perm", 1, true) then return nil, true end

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

  local bare = tonumber(s:match("^(%d+)"))
  if bare and bare > 0 then return bare, false end
  return nil, false
end

local function build_entry(raw_name, raw_dur, now)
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

local function emit_affects(core)
  local list = {}
  for _, entry in pairs(affects) do
    table.insert(list, entry)
  end
  core.emit("affects:set", list)
end

local function emit_status(core)
  core.emit("status:bars", {
    { id = "hp", label = "HP", cur = vitals.hp, max = vitals.maxhp, width = 10, style = "hp" },
    { id = "mp", label = "MP", cur = vitals.mana, max = vitals.maxmana, width = 8, style = "cyan" },
    { id = "mv", label = "MV", cur = vitals.moves, max = vitals.maxmoves, width = 8, style = "yellow" },
  })

  local qt_style = "ok"
  if vitals.qt > 0 and vitals.qt <= 5 then
    qt_style = "danger"
  elseif vitals.qt == 0 then
    qt_style = "bold"
  end

  local h_style = (vitals.hunger <= 25) and "warn" or nil
  local t_style = (vitals.thirst <= 25) and "danger" or nil

  core.emit("status:badges", {
    { label = "TNL", value = vitals.tnl, style = "bold" },
    { label = "QT", value = vitals.qt .. "m", style = qt_style },
    { label = "H", value = vitals.hunger, style = h_style },
    { label = "T", value = vitals.thirst, style = t_style },
  })

  if vitals.enemy ~= "" then
    core.emit("status:target", { name = vitals.enemy, pct = vitals.enemypct })
  else
    core.emit("status:target", nil)
  end

  core.emit("status:clock", vitals.mud_time)
end

function M.is_prompt_line(clean)
  return clean:find("hp ", 1, true) and clean:find("tnl]", 1, true)
end

function M.sync_on_connect(core)
  core.set_sync_flag("time", true)
  rune.send("time")
  core.set_sync_flag("saff", true)
  rune.send("saff")
end

function M.init(core)
  load_id_cache(core)

  rune.gmcp.subscribe("Char")
  rune.gmcp.subscribe("Comm")
  rune.gmcp.subscribe("Room")
  rune.gmcp.subscribe("Group")

  local function apply_vitals(data)
    if not data then return end
    vitals.hp       = tonumber(data.hp)       or vitals.hp
    vitals.maxhp    = tonumber(data.maxhp)    or vitals.maxhp
    vitals.mana     = tonumber(data.mana)     or vitals.mana
    vitals.maxmana  = tonumber(data.maxmana)  or vitals.maxmana
    vitals.moves    = tonumber(data.moves)    or vitals.moves
    vitals.maxmoves = tonumber(data.maxmoves) or vitals.maxmoves
    emit_status(core)
  end

  rune.gmcp.on("Char.Vitals", apply_vitals, { name = "aard-gmcp-vitals" })
  rune.gmcp.on("Char.Maxstats", apply_vitals, { name = "aard-gmcp-maxstats" })

  rune.gmcp.on("Char.Status", function(data)
    if not data then return end
    vitals.tnl      = tonumber(data.tnl)      or vitals.tnl
    vitals.hunger   = tonumber(data.hunger)   or vitals.hunger
    vitals.thirst   = tonumber(data.thirst)   or vitals.thirst
    vitals.enemy    = data.enemy              or ""
    vitals.enemypct = tonumber(data.enemypct) or 0
    emit_status(core)
  end, { name = "aard-gmcp-status" })

  rune.gmcp.on("Comm.Channel", function(data)
    if not data or not data.msg then return end
    local chan = (data.chan or ""):lower()
    local kind = "channel"
    if chan == "gtell" then kind = "party"
    elseif chan == "tell" or chan == "reply" then kind = "tell"
    end
    core.emit("comms:message", { channel = chan, kind = kind, text = data.msg })
  end, { name = "aard-gmcp-chat" })

  rune.gmcp.on("Group", function(data)
    if not data or not data.members or #data.members == 0 then
      core.emit("group:update", nil)
      return
    end
    local members = {}
    for _, m in ipairs(data.members) do
      local info = m.info or m
      table.insert(members, {
        name = tostring(m.name or "?"),
        level = tonumber(info.lvl) or 0,
        hp = tonumber(info.hp) or 0,
        max_hp = tonumber(info.mhp) or tonumber(info.maxhp) or 1,
      })
    end
    core.emit("group:update", { title = data.groupname or "Group", members = members })
  end, { name = "aard-gmcp-group" })

  rune.gmcp.on("Room.Info", function(data)
    if type(data) ~= "table" then return end
    core.emit("room:info", { id = data.num, exits = data.exits })
  end, { name = "aard-gmcp-room-exits" })

  rune.trigger.regex("^\\{/?chan", function() return false end, { name = "aard-gag-chantags" })
  rune.trigger.regex("^\\{/?room(?:chars|objs)\\}\\s*$", function() return false end, { name = "aard-gag-roomtags" })
  rune.trigger.starts("INFO:", function(_, ctx)
    core.emit("events:push", ctx.line:raw())
    return false
  end, { name = "aard-event-info" })

  rune.trigger.regex("\\[(\\d+)/(\\d+)hp\\s+(\\d+)/(\\d+)mn\\s+(\\d+)/(\\d+)mv\\s+(\\d+)qt\\s+(\\d+)tnl\\]", function(m)
    vitals.hp, vitals.maxhp     = tonumber(m[1]) or vitals.hp, tonumber(m[2]) or vitals.maxhp
    vitals.mana, vitals.maxmana   = tonumber(m[3]) or vitals.mana, tonumber(m[4]) or vitals.maxmana
    vitals.moves, vitals.maxmoves = tonumber(m[5]) or vitals.moves, tonumber(m[6]) or vitals.maxmoves
    vitals.qt, vitals.tnl         = tonumber(m[7]) or 0, tonumber(m[8]) or vitals.tnl
    emit_status(core)
  end, { name = "aard-prompt-vitals" })

  rune.trigger.regex("Hunger\\s*:\\s*(\\d+)", function(m)
    vitals.hunger = tonumber(m[1]) or vitals.hunger
    emit_status(core)
  end, { name = "aard-score-hunger" })

  rune.trigger.regex("Thirst\\s*:\\s*(\\d+)", function(m)
    vitals.thirst = tonumber(m[1]) or vitals.thirst
    emit_status(core)
  end, { name = "aard-score-thirst" })

  rune.trigger.regex("It is (.+?) (?:during|in) the", function(m)
    vitals.mud_time = m[1]
    emit_status(core)
    if core.consume_sync_flag("time") then return false end
  end, { name = "aard-mud-time" })

  rune.trigger.regex("It is the year of", function()
    if core.consume_sync_flag("time") then return false end
  end, { name = "aard-mud-time-year" })

  rune.trigger.regex("^\\{affon\\}([^,]+)(?:,(.*))?$", function(m)
    local name, entry = build_entry(m[1], m[2], os.time())
    if name and entry then
      if entry.id and id_to_name[entry.id] == nil then
        id_to_name[entry.id] = name
        save_id_cache(core)
      end
      affects[name] = entry
      core.emit("affects:add", entry)
    end
    return false
  end, { name = "aard-affon" })

  rune.trigger.regex("^\\{affoff\\}(.+)$", function(m)
    local token = trim(m[1])
    affects[token] = nil
    if id_to_name[token] then affects[id_to_name[token]] = nil end
    core.emit("affects:remove", id_to_name[token] or token)
    return false
  end, { name = "aard-affoff" })

  rune.trigger.regex("^You have the following skill/spell modifiers:", function()
    capturing_mods = true
    passive_mods = {}
  end, { name = "aard-aff-mods-start" })

  rune.trigger.regex("^\\s*([A-Za-z' -]+?)\\s+:\\s*([+-]?\\d+)\\s*$", function(m)
    if not capturing_mods then return end
    passive_mods[trim(m[1])] = trim(m[2])
    core.emit("affects:mods", passive_mods)
  end, { name = "aard-aff-mods-line" })

  rune.trigger.regex("^\\{sfail\\}", function() return false end, { name = "aard-gag-sfail" })

  rune.trigger.regex("^You are affected by the following:", function()
    capturing_mods = false
    pending_saff = {}
    if core.consume_sync_flag("saff") then gag_saff_block = true end
    if gag_saff_block then return false end
  end, { name = "aard-saff-header" })

  rune.trigger.regex("^(?:Spell|Skill)\\s*:\\s*(.+?)\\s*\\(([^)]+)\\)", function(m)
    local name, entry = build_entry(m[1], m[2], os.time())
    if name and entry then
      if pending_saff then
        pending_saff[name] = entry
      else
        affects[name] = entry
        core.emit("affects:add", entry)
      end
    end
    if gag_saff_block then return false end
  end, { name = "aard-saff-line" })

  rune.trigger.regex("^You are affected by \\d+ skills? and \\d+ spells?\\.", function()
    capturing_mods = false
    if pending_saff then
      affects = pending_saff
      pending_saff = nil
      emit_affects(core)
    end
    local was_gagged = gag_saff_block
    gag_saff_block = false
    if was_gagged then return false end
  end, { name = "aard-saff-footer" })

  rune.trigger.regex("^You are not affected by any skills or spells\\.", function()
    capturing_mods = false
    pending_saff = nil
    affects = {}
    core.emit("affects:clear")
    local was_gagged = gag_saff_block
    gag_saff_block = false
    if was_gagged then return false end
  end, { name = "aard-saff-empty" })

  rune.trigger.regex("^Queueing (?:spell|skill) : ", function()
    pending_spellup_sync = true
  end, { name = "aard-spellup-queued" })

  rune.trigger.regex("^\\[(?:\\*Time to VOTE\\*\\].*)?>\\s*$", function()
    if pending_spellup_sync and core.is_connected() then
      pending_spellup_sync = false
      gag_saff_block = true
      rune.send("saff")
    end
  end, { name = "aard-spellup-saff-sync" })

  local in_map_block = false

  rune.trigger.regex("^.*$", function(_, ctx)
    local clean = ctx.line:clean():match("^%s*(.-)%s*$")

    if clean == "<MAPSTART>" or clean == "{BIGMAP}" then
      in_map_block = true
      core.emit("map:capture", { action = "start", raw = ctx.line:raw() })
      return false
    end

    if clean == "<MAPEND>" or clean == "{/BIGMAP}" then
      in_map_block = false
      core.emit("map:capture", { action = "end", raw = ctx.line:raw() })
      return false
    end

    if in_map_block and M.is_prompt_line(clean) then
      in_map_block = false
      core.emit("map:capture", { action = "prompt" })
      return
    end

    if in_map_block then
      core.emit("map:capture", { action = "line", clean = clean, raw = ctx.line:raw() })
      return false
    end
  end, { name = "aard-map-capture" })

  local door_patterns = {
    "^You open the door\\.",
    "^You close the door\\.",
    "closes the .+\\.$",
  }
  for i, pat in ipairs(door_patterns) do
    rune.trigger.regex(pat, function()
      core.emit("map:refresh_requested", { echo_main = false })
    end, { name = "aard-door-map-" .. i })
  end

  emit_status(core)
end

return M