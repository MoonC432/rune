-- ~/.config/rune/modules/status.lua
-- Generic schema-driven vitals bar.

local M = {}

local state = {
  bars = {},     -- { { id, label, cur, max, width, style } }
  badges = {},   -- { { label, value, style } }
  target = nil,  -- { name, pct }
  clock = nil,   -- string
}

local function style_bar(style, pct, s)
  if style == "hp" then
    if pct > 0.60 then return rune.style.green(s) end
    if pct > 0.30 then return rune.style.yellow(s) end
    return rune.style.bold(rune.style.red(s))
  end
  if style == "cyan" then return rune.style.cyan(s) end
  if style == "yellow" then return rune.style.yellow(s) end
  if style == "red" then return rune.style.red(s) end
  return s
end

local function style_badge(style, text)
  if style == "danger" then return rune.style.bold(rune.style.red(text)) end
  if style == "warn" then return rune.style.yellow(text) end
  if style == "ok" then return rune.style.green(text) end
  if style == "bold" then return rune.style.bold(text) end
  return text
end

function M.init(core)
  rune.ui.bar("status", function()
    local parts = {}

    for _, b in ipairs(state.bars) do
      local cur = tonumber(b.cur) or 0
      local max = tonumber(b.max) or 0
      local width = tonumber(b.width) or 8
      local pct = (max > 0) and (cur / max) or 1
      local bar = core.gauge(cur, max, width, function(s)
        return style_bar(b.style, pct, s)
      end)
      table.insert(parts, string.format("%s %d/%d %s", b.label or b.id or "?", cur, max, bar))
    end

    for _, badge in ipairs(state.badges) do
      local txt = badge.label and (badge.label .. ": " .. tostring(badge.value)) or tostring(badge.value)
      table.insert(parts, style_badge(badge.style, txt))
    end

    if state.target and state.target.name and state.target.name ~= "" then
      local pct = tonumber(state.target.pct) or 0
      local tbar = core.gauge(pct, 100, 8, rune.style.red)
      table.insert(parts, string.format("%s %d%% %s", rune.style.bold(state.target.name), pct, tbar))
    end

    if state.clock and state.clock ~= "" then
      table.insert(parts, state.clock)
    end

    return " " .. table.concat(parts, " | ") .. " "
  end)

  core.on("status:bars", function(bars)
    if type(bars) == "table" then
      state.bars = bars
      rune.ui.refresh_bars()
    end
  end)

  core.on("status:badges", function(badges)
    if type(badges) == "table" then
      state.badges = badges
      rune.ui.refresh_bars()
    end
  end)

  core.on("status:target", function(target)
    state.target = target
    rune.ui.refresh_bars()
  end)

  core.on("status:clock", function(clock)
    state.clock = clock
    rune.ui.refresh_bars()
  end)
end

return M