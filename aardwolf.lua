-- ~/.config/rune/aardwolf.lua
-- Complete Aardwolf configuration for Rune MUD Client

-----------------------------------------------------------------------
-- 0. GMCP SUBSCRIPTIONS
-----------------------------------------------------------------------
rune.gmcp.subscribe("Char")
rune.gmcp.subscribe("Comm")
rune.gmcp.subscribe("Room")
rune.gmcp.subscribe("Group")

-----------------------------------------------------------------------
-- 1. MAP ROUTING -> "map" pane
-----------------------------------------------------------------------
local capturing_map = false
local show_next_map_in_main = false

-- Type `mmap` to print the map in BOTH main output and the `map` pane
rune.alias.exact("mmap", function()
  show_next_map_in_main = true
  rune.send("map")
end)

rune.trigger.regex("^.*$", function(_, ctx)
  local clean = ctx.line:clean():match("^%s*(.-)%s*$")

  if clean == "<MAPSTART>" or clean == "{BIGMAP}" then
    capturing_map = true
    rune.pane.clear("map")
    if not show_next_map_in_main then
      return false
    end
    return
  end

  if clean == "<MAPEND>" or clean == "{/BIGMAP}" then
    capturing_map = false
    local keep = show_next_map_in_main
    show_next_map_in_main = false
    if not keep then
      return false
    end
    return
  end

  if capturing_map and clean:find("hp ", 1, true) and clean:find("tnl]", 1, true) then
    capturing_map = false
    show_next_map_in_main = false
    return
  end

  if capturing_map then
    rune.pane.write("map", ctx.line:raw())
    if not show_next_map_in_main then
      return false
    end
  end
end, { name = "aard-map-capture" })


-----------------------------------------------------------------------
-- 2. ROOM CHARS & ITEMS -> "roomchars" pane (Color-coded)
-- Requires in-game: `tags roomchars on` and `tags roomobjs on`
-----------------------------------------------------------------------
local room_players = {}
local room_npcs    = {}
local room_items   = {}

local capturing_chars = false
local capturing_objs  = false

local function render_room_entities()
  rune.pane.clear("roomchars")

  -- 1. Players (Bold Cyan)
  for _, line in ipairs(room_players) do
    rune.pane.write("roomchars", rune.style.bold(rune.style.cyan(" [P] " .. line)))
  end

  -- 2. NPCs / Mobs (Bold Green if Quest mob, Yellow otherwise)
  for _, line in ipairs(room_npcs) do
    if line:find("(Quest)", 1, true) then
      rune.pane.write("roomchars", rune.style.bold(rune.style.green(" [Q] " .. line)))
    else
      rune.pane.write("roomchars", rune.style.yellow(" [M] " .. line))
    end
  end

  -- 3. Items on the ground (White/Default with [I] tag)
  if #room_items > 0 then
    if (#room_players + #room_npcs) > 0 then
      rune.pane.write("roomchars", " --------------------")
    end
    for _, line in ipairs(room_items) do
      rune.pane.write("roomchars", " [I] " .. line)
    end
  end

  if (#room_players + #room_npcs + #room_items) == 0 then
    rune.pane.write("roomchars", " (Empty room)")
  end
end

-- Capture {roomchars} (Players + NPCs)
rune.trigger.regex("^.*$", function(_, ctx)
  local clean = ctx.line:clean()

  if clean:find("{roomchars}", 1, true) then
    capturing_chars = true
    room_players = {}
    room_npcs = {}
    return false
  end

  if clean:find("{/roomchars}", 1, true) then
    capturing_chars = false
    render_room_entities()
    return false
  end

  if capturing_chars and clean:find("hp ", 1, true) and clean:find("tnl]", 1, true) then
    capturing_chars = false
    render_room_entities()
    return
  end

  if capturing_chars then
    local trimmed = clean:match("^%s*(.-)%s*$")
    if trimmed ~= "" then
      if trimmed:find("(Player)", 1, true) then
        -- Strip "(Player) " prefix since [P] + cyan already marks them
        local short = trimmed:gsub("^%(Player%)%s*", "")
        table.insert(room_players, short)
      else
        table.insert(room_npcs, trimmed)
      end
    end
    return false
  end
end, { name = "aard-roomchars-capture" })

-- Capture {roomobjs} (Items on the ground)
rune.trigger.regex("^.*$", function(_, ctx)
  local clean = ctx.line:clean()

  if clean:find("{roomobjs}", 1, true) then
    capturing_objs = true
    room_items = {}
    return false
  end

  if clean:find("{/roomobjs}", 1, true) then
    capturing_objs = false
    render_room_entities()
    return false
  end

  if capturing_objs and clean:find("hp ", 1, true) and clean:find("tnl]", 1, true) then
    capturing_objs = false
    render_room_entities()
    return
  end

  if capturing_objs then
    local trimmed = clean:match("^%s*(.-)%s*$")
    if trimmed ~= "" then
      table.insert(room_items, trimmed)
    end
    return false
  end
end, { name = "aard-roomobjs-capture" })


-----------------------------------------------------------------------
-- 3. CHANNELS, GROUP CHAT (GTELL) & TELLS -> "chat" pane
-----------------------------------------------------------------------
rune.gmcp.on("Comm.Channel", function(data)
  if not data or not data.msg then return end

  local chan = (data.chan or ""):lower()

  if chan == "gtell" then
    local line = rune.style.bold(rune.style.cyan(data.msg))
    rune.pane.write("chat", line)
    rune.pane.write("events", line)
  elseif chan == "tell" or chan == "reply" then
    rune.pane.write("chat", rune.style.bold(rune.style.yellow(data.msg)))
  else
    rune.pane.write("chat", data.msg)
  end
end, { name = "aard-gmcp-chat" })

rune.trigger.regex("^\\{/?chan", function()
  return false
end, { name = "aard-gag-chantags" })

-----------------------------------------------------------------------
-- 4. GAME EVENTS -> "events" pane
-----------------------------------------------------------------------
rune.trigger.starts("INFO:", function(_, ctx)
  rune.pane.write("events", ctx.line:raw())
  return false
end, { name = "aard-event-info" })

-----------------------------------------------------------------------
-- 5. STATUS BAR -> "status" bar
-----------------------------------------------------------------------
local state = {
  hp = 0, maxhp = 0,
  mana = 0, maxmana = 0,
  moves = 0, maxmoves = 0,
  tnl = 0, qt = 0,
  hunger = 100, thirst = 100,
  mud_time = "Time: ?",
  enemy = "", enemypct = 0,
}

local function gauge(cur, max, width, color_fn)
  local pct = (max > 0) and math.max(0, math.min(1, cur / max)) or 0
  local filled = math.floor(pct * width + 0.5)
  local empty  = width - filled
  local bar = string.rep("█", filled) .. string.rep("░", empty)
  if type(color_fn) == "function" then
    return color_fn(bar)
  end
  return bar
end

local function hp_color(s)
  local pct = (state.maxhp > 0) and (state.hp / state.maxhp) or 1
  if pct > 0.60 then
    return rune.style.green(s)
  elseif pct > 0.30 then
    return rune.style.yellow(s)
  else
    return rune.style.bold(rune.style.red(s))
  end
end

rune.ui.bar("status", function()
  local parts = {}

  table.insert(parts, string.format("HP %d/%d %s",
    state.hp, state.maxhp, gauge(state.hp, state.maxhp, 10, hp_color)))
  table.insert(parts, string.format("MP %d/%d %s",
    state.mana, state.maxmana, gauge(state.mana, state.maxmana, 8, rune.style.cyan)))
  table.insert(parts, string.format("MV %d/%d %s",
    state.moves, state.maxmoves, gauge(state.moves, state.maxmoves, 8, rune.style.yellow)))

  local qt_str = string.format("QT: %dm", state.qt)
  if state.qt > 0 and state.qt <= 5 then
    qt_str = rune.style.bold(rune.style.red(qt_str))
  elseif state.qt > 0 then
    qt_str = rune.style.green(qt_str)
  end
  table.insert(parts, string.format("TNL: %s | %s",
    rune.style.bold(tostring(state.tnl)), qt_str))

  local h_str = (state.hunger <= 25)
    and rune.style.yellow(string.format("H:%d", state.hunger))
    or  string.format("H:%d", state.hunger)
  local t_str = (state.thirst <= 25)
    and rune.style.red(string.format("T:%d", state.thirst))
    or  string.format("T:%d", state.thirst)
  table.insert(parts, h_str .. " " .. t_str)

  if state.enemy ~= "" then
    local epct = tonumber(state.enemypct) or 0
    table.insert(parts, string.format("%s %d%% %s",
      rune.style.bold(state.enemy), epct, gauge(epct, 100, 8, rune.style.red)))
  end

  table.insert(parts, state.mud_time)

  return " " .. table.concat(parts, " | ") .. " "
end)

local function on_vitals(data)
  if not data then return end
  state.hp       = tonumber(data.hp)       or state.hp
  state.maxhp    = tonumber(data.maxhp)    or state.maxhp
  state.mana     = tonumber(data.mana)     or state.mana
  state.maxmana  = tonumber(data.maxmana)  or state.maxmana
  state.moves    = tonumber(data.moves)    or state.moves
  state.maxmoves = tonumber(data.maxmoves) or state.maxmoves
  rune.ui.refresh_bars()
end

rune.gmcp.on("Char.Vitals", on_vitals, { name = "aard-gmcp-vitals" })
rune.gmcp.on("Char.Maxstats", on_vitals, { name = "aard-gmcp-maxstats" })

rune.gmcp.on("Char.Status", function(data)
  if not data then return end
  state.tnl      = tonumber(data.tnl)      or state.tnl
  state.hunger   = tonumber(data.hunger)   or state.hunger
  state.thirst   = tonumber(data.thirst)   or state.thirst
  state.enemy    = data.enemy              or ""
  state.enemypct = tonumber(data.enemypct) or 0
  rune.ui.refresh_bars()
end, { name = "aard-gmcp-status" })

rune.trigger.regex("\\[(\\d+)/(\\d+)hp\\s+(\\d+)/(\\d+)mn\\s+(\\d+)/(\\d+)mv\\s+(\\d+)qt\\s+(\\d+)tnl\\]", function(m)
  state.hp       = tonumber(m[1]) or state.hp
  state.maxhp    = tonumber(m[2]) or state.maxhp
  state.mana     = tonumber(m[3]) or state.mana
  state.maxmana  = tonumber(m[4]) or state.maxmana
  state.moves    = tonumber(m[5]) or state.moves
  state.maxmoves = tonumber(m[6]) or state.maxmoves
  state.qt       = tonumber(m[7]) or 0
  state.tnl      = tonumber(m[8]) or state.tnl
  rune.ui.refresh_bars()
end, { name = "aard-prompt-vitals" })

rune.trigger.regex("Hunger\\s*:\\s*(\\d+)", function(m)
  state.hunger = tonumber(m[1]) or state.hunger
  rune.ui.refresh_bars()
end, { name = "aard-score-hunger" })

rune.trigger.regex("Thirst\\s*:\\s*(\\d+)", function(m)
  state.thirst = tonumber(m[1]) or state.thirst
  rune.ui.refresh_bars()
end, { name = "aard-score-thirst" })

-- Aardwolf in-game time capture (NO recursive send inside trigger!)
local gag_next_time = false

rune.trigger.regex("It is (.+?) (?:during|in) the", function(m)
  state.mud_time = m[1]
  rune.ui.refresh_bars()
  if gag_next_time then return false end
end, { name = "aard-mud-time" })

rune.trigger.regex("It is the year of", function()
  if gag_next_time then
    gag_next_time = false
    return false
  end
end, { name = "aard-mud-time-year" })

-----------------------------------------------------------------------
-- 6. NUMPAD NAVIGATION & SPEEDWALK ALIAS (`nnsse` / `3n2e`)
-----------------------------------------------------------------------
local numpad_binds = {
  ["ctrl+shift+f1"] = "n",
  ["ctrl+shift+f2"] = "s",
  ["ctrl+shift+f3"] = "e",
  ["ctrl+shift+f4"] = "w",
  ["ctrl+shift+f5"] = "u",
  ["ctrl+shift+f6"] = "d",
  ["ctrl+shift+f7"] = "look",
  ["ctrl+shift+f8"] = "scan",
}

for key, cmd in pairs(numpad_binds) do
  rune.bind(key, function()
    rune.send(cmd)
  end)
end

rune.alias.regex("^((?:\\d*[nsewud]){2,})$", function(m)
  local path = m[1]
  local ignore = { news = true, used = true, send = true, dues = true, nude = true, dune = true, sewn = true }
  if ignore[path:lower()] then
    rune.send(path)
    return
  end
  rune.send("run " .. path)
end, { name = "aard-speedwalk" })

-----------------------------------------------------------------------
-- 7. CONFIGURABLE COMBAT QUICK SLOTS (Alt+1 .. Alt+0)
-----------------------------------------------------------------------
local quick_slots = {
  ["1"] = "c 'magic missile'",
  ["2"] = "c 'chill touch'",
  ["3"] = "c 'armor'",
  ["4"] = "c 'cure light'",
  ["5"] = "quaff heal",
  ["6"] = "quaff mana",
  ["7"] = "consider all",
  ["8"] = "scan",
  ["9"] = "where",
  ["0"] = "recall",
}

for key, _ in pairs(quick_slots) do
  rune.bind("alt+" .. key, function()
    local cmd = quick_slots[key]
    if cmd and cmd ~= "" then
      rune.send(cmd)
    end
  end)
end

rune.alias.regex("^slot\\s+([0-9])\\s+(.+)$", function(m)
  local slot, cmd = m[1], m[2]
  quick_slots[slot] = cmd
  rune.echo(rune.style.cyan(string.format("[QuickSlot] Alt+%s -> %s", slot, cmd)))
end, { name = "aard-set-slot" })

rune.alias.exact("slots", function()
  rune.echo(rune.style.bold("=== Quick Slots (Alt+0..9) ==="))
  for _, k in ipairs({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }) do
    rune.echo(string.format("  Alt+%s : %s", k, quick_slots[k] or "(empty)"))
  end
end)

-----------------------------------------------------------------------
-- 8. ACTIVE BUFFS & MODIFIERS TRACKER -> "affects" pane
-----------------------------------------------------------------------
local active_affects = {}
local passive_mods   = {}
local capturing_mods = false
local gag_next_saff  = false

local function render_affects()
  rune.pane.clear("affects")
  local names = {}
  for name, _ in pairs(active_affects) do
    table.insert(names, name)
  end
  table.sort(names)

  if #names == 0 then
    rune.pane.write("affects", rune.style.yellow(" (No active buffs)"))
  else
    for _, name in ipairs(names) do
      local dur = active_affects[name]
      if dur and dur ~= "" then
        local line = string.format(" %-18s %s", name, dur)
        local num = tonumber(dur:match("(%d+)"))
        if num and num <= 2 then
          rune.pane.write("affects", rune.style.bold(rune.style.red(line)))
        else
          rune.pane.write("affects", rune.style.green(line))
        end
      else
        rune.pane.write("affects", rune.style.green(" " .. name))
      end
    end
  end

  -- Show passive skill/spell modifiers from `aff` if any exist
  local mod_names = {}
  for name, _ in pairs(passive_mods) do
    table.insert(mod_names, name)
  end
  if #mod_names > 0 then
    table.sort(mod_names)
    rune.pane.write("affects", " --------------------")
    for _, name in ipairs(mod_names) do
      rune.pane.write("affects", rune.style.cyan(string.format(" %-18s %s", name, passive_mods[name])))
    end
  end
end

-- Live updates via `tags afftags on`
rune.trigger.regex("^\\{affon\\}([^,]+)(?:,(.*))?$", function(m)
  local spell = m[1]:match("^%s*(.-)%s*$")
  local dur   = m[2] and m[2]:match("^%s*(.-)%s*$") or ""
  active_affects[spell] = dur
  render_affects()
  return false
end, { name = "aard-affon" })

rune.trigger.regex("^\\{affoff\\}(.+)$", function(m)
  local spell = m[1]:match("^%s*(.-)%s*$")
  active_affects[spell] = nil
  render_affects()
  return false
end, { name = "aard-affoff" })

-- Capture `aff` skill/spell modifiers block
rune.trigger.regex("^You have the following skill/spell modifiers:", function()
  capturing_mods = true
  passive_mods = {}
end, { name = "aard-aff-mods-start" })

rune.trigger.regex("^\\s*([A-Za-z' -]+?)\\s+:\\s*([+-]?\\d+)\\s*$", function(m)
  if not capturing_mods then return end
  local skill = m[1]:match("^%s*(.-)%s*$")
  local val   = m[2]:match("^%s*(.-)%s*$")
  passive_mods[skill] = val
  render_affects()
end, { name = "aard-aff-mods-line" })

-- Optional: gag raw {sfail}... spell-failure tags from main output
rune.trigger.regex("^\\{sfail\\}", function()
  return false
end, { name = "aard-gag-sfail" })


-- Parse `saff` / `aff` active buffs
rune.trigger.regex("^You are affected by the following:", function()
  capturing_mods = false
  active_affects = {}
  render_affects()
  if gag_next_saff then return false end
end, { name = "aard-saff-header" })

rune.trigger.regex("^(?:Spell|Skill)\\s*:\\s*(.+?)\\s*\\(([^)]+)\\)", function(m)
  local spell = m[1]:match("^%s*(.-)%s*$")
  local dur   = m[2]:match("^%s*(.-)%s*$")
  active_affects[spell] = dur
  render_affects()
  if gag_next_saff then return false end
end, { name = "aard-saff-line" })

rune.trigger.regex("^You are affected by \\d+ skills? and \\d+ spells?\\.", function()
  capturing_mods = false
  if gag_next_saff then
    gag_next_saff = false
    return false
  end
end, { name = "aard-saff-footer" })

rune.trigger.regex("^You are not affected by any skills or spells\\.", function()
  capturing_mods = false
  active_affects = {}
  render_affects()
  if gag_next_saff then
    gag_next_saff = false
    return false
  end
end, { name = "aard-saff-empty" })

render_affects()


-- 9. GROUP / PARTY TRACKER -> "group" pane (via GMCP Group)

local function render_group(data)
rune.pane.clear("group")
if not data or not data.members or #data.members == 0 then
rune.pane.write("group", rune.style.yellow(" (Not in a group)"))
return
end
local title = string.format(" %s (%d)", data.groupname or "Group", #data.members)
rune.pane.write("group", rune.style.bold(title))
for _, m in ipairs(data.members) do
local info = m.info or m
local name = m.name or "?"
local hp   = tonumber(info.hp) or 0
local mhp  = tonumber(info.mhp) or tonumber(info.maxhp) or 1
local lvl  = tonumber(info.lvl) or 0
local pct = (mhp > 0) and (hp / mhp) or 1
local bar = gauge(hp, mhp, 6, function(s)
if pct > 0.60 then return rune.style.green(s)
elseif pct > 0.30 then return rune.style.yellow(s)
else return rune.style.bold(rune.style.red(s)) end
end)
rune.pane.write("group", string.format(
" %-10s [L%d] %s %d/%d",
name:sub(1, 10), lvl, bar, hp, mhp
))
end
end
rune.gmcp.on("Group", render_group, { name = "aard-gmcp-group" })
render_group(nil)

-- 10. ONE-TIME AUTO-SYNC ON LOAD (Runs once when connected)

if rune.is_connected and rune.is_connected() then
gag_next_time = true
rune.send("time")
gag_next_saff = true
rune.send("saff")
end