local M = {}

local state = {
  hp = 0, maxhp = 0,
  mana = 0, maxmana = 0,
  moves = 0, maxmoves = 0,
  tnl = 0, qt = 0,
  hunger = 100, thirst = 100,
  mud_time = "Time: ?",
  enemy = "", enemypct = 0,
}

local function hp_color(s)
  local pct = (state.maxhp > 0) and (state.hp / state.maxhp) or 1
  if pct > 0.60 then return rune.style.green(s) end
  if pct > 0.30 then return rune.style.yellow(s) end
  return rune.style.bold(rune.style.red(s))
end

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

function M.init(core)
  rune.ui.bar("status", function()
    local parts = {
      string.format("HP %d/%d %s", state.hp, state.maxhp, core.gauge(state.hp, state.maxhp, 10, hp_color)),
      string.format("MP %d/%d %s", state.mana, state.maxmana, core.gauge(state.mana, state.maxmana, 8, rune.style.cyan)),
      string.format("MV %d/%d %s", state.moves, state.maxmoves, core.gauge(state.moves, state.maxmoves, 8, rune.style.yellow)),
    }

    local qt_str = string.format("QT: %dm", state.qt)
    if state.qt > 0 and state.qt <= 5 then
      qt_str = rune.style.bold(rune.style.red(qt_str))
    elseif state.qt > 0 then
      qt_str = rune.style.green(qt_str)
    end
    table.insert(parts, string.format("TNL: %s | %s", rune.style.bold(tostring(state.tnl)), qt_str))

    local h_str = (state.hunger <= 25) and rune.style.yellow("H:" .. state.hunger) or ("H:" .. state.hunger)
    local t_str = (state.thirst <= 25) and rune.style.red("T:" .. state.thirst) or ("T:" .. state.thirst)
    table.insert(parts, h_str .. " " .. t_str)

    if state.enemy ~= "" then
      local epct = tonumber(state.enemypct) or 0
      table.insert(parts, string.format("%s %d%% %s",
        rune.style.bold(state.enemy), epct, core.gauge(epct, 100, 8, rune.style.red)))
    end

    table.insert(parts, state.mud_time)
    return " " .. table.concat(parts, " | ") .. " "
  end)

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
    state.hp, state.maxhp       = tonumber(m[1]) or state.hp, tonumber(m[2]) or state.maxhp
    state.mana, state.maxmana     = tonumber(m[3]) or state.mana, tonumber(m[4]) or state.maxmana
    state.moves, state.maxmoves   = tonumber(m[5]) or state.moves, tonumber(m[6]) or state.maxmoves
    state.qt, state.tnl           = tonumber(m[7]) or 0, tonumber(m[8]) or state.tnl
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

  rune.trigger.regex("It is (.+?) (?:during|in) the", function(m)
    state.mud_time = m[1]
    rune.ui.refresh_bars()
    if core.consume_sync_flag("time") then return false end
  end, { name = "aard-mud-time" })

  rune.trigger.regex("It is the year of", function()
    if core.consume_sync_flag("time") then return false end
  end, { name = "aard-mud-time-year" })
end

return M