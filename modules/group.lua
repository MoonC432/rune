-- ~/.config/rune/modules/group.lua
local M = {}

local function member_color(pct)
  if pct > 0.60 then return rune.style.green end
  if pct > 0.30 then return rune.style.yellow end
  return function(s) return rune.style.bold(rune.style.red(s)) end
end

function M.init(core)
  local function render_group(data)
    rune.pane.clear("group")
    if not data or not data.members or #data.members == 0 then
      rune.pane.write("group", rune.style.yellow(" (Not in a group)"))
      return
    end

    rune.pane.write("group", rune.style.bold(string.format(" %s (%d)", data.title or "Group", #data.members)))
    for _, m in ipairs(data.members) do
      local hp  = tonumber(m.hp) or 0
      local mhp = tonumber(m.max_hp) or 1
      local pct = (mhp > 0) and (hp / mhp) or 1
      local bar = core.gauge(hp, mhp, 6, member_color(pct))
      rune.pane.write("group", string.format(
        " %-10s [L%d] %s %d/%d",
        tostring(m.name or "?"):sub(1, 10), tonumber(m.level) or 0, bar, hp, mhp
      ))
    end
  end

  core.on("group:update", render_group)
  render_group(nil)
end

return M