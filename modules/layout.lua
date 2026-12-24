-- ~/.config/rune/modules/layout.lua
-- Capability-aware multi-pane layout builder and toggle binder.

local M = {}

local DEFAULT_TOGGLES = {
  f1 = { "chat", "map", "roomchars" },
  f2 = { "affects" },
  f3 = { "events" },
  f4 = { "group" },
}

local function has_pane(caps, name)
  if not caps or next(caps) == nil then return true end
  return caps[name] == true
end

local function compact_children(list)
  local out = {}
  for _, node in ipairs(list) do
    if node then table.insert(out, node) end
  end
  return out
end


local events_expanded = false
local last_opts = nil
local last_core = nil

local function effective_events_size(opts)
  local base = tonumber(opts.events_size) or 5
  if not events_expanded then
    return base
  end
  if tonumber(opts.events_expanded_size) then
    return tonumber(opts.events_expanded_size)
  end
  -- Fallback when Rune doesn't expose exact terminal row count in Lua
  return math.max(base * 3, 16)
end

function M.toggle_events_expand()
  events_expanded = not events_expanded
  if last_core and last_opts then
    M.apply(last_core, last_opts)
  end
  return events_expanded
end


function M.apply(core, opts)
  opts = opts or {}
  last_core = core
  last_opts = opts
  local caps = core and core.get_capabilities and core.get_capabilities() or {}

  local left_size    = opts.left_size or 56
  local map_row_size = opts.map_row_size or 24
  local map_size     = opts.map_size or 32
  local events_size  = effective_events_size(opts)
  local right_size   = opts.right_size or 34
  local group_size   = opts.group_size or 14
  local toggles      = opts.toggles or DEFAULT_TOGGLES

  local active_panes = {}
  
  local map_row_children = compact_children({
    has_pane(caps, "map") and (function() active_panes.map = true; return { type = "pane", name = "map", size = map_size } end)() or nil,
    has_pane(caps, "roomchars") and (function() active_panes.roomchars = true; return { type = "pane", name = "roomchars" } end)() or nil,
  })

  local left_children = compact_children({
    has_pane(caps, "chat") and (function() active_panes.chat = true; return { type = "pane", name = "chat" } end)() or nil,
    (#map_row_children > 0) and { type = "row", size = map_row_size, children = map_row_children } or nil,
  })

  local center_children = compact_children({
    has_pane(caps, "events") and (function() active_panes.events = true; return { type = "pane", name = "events", size = events_size, border = "horizontal" } end)() or nil,
    { type = "pane", name = "output", border = "none" },
  })

  local right_children = compact_children({
    has_pane(caps, "affects") and (function() active_panes.affects = true; return { type = "pane", name = "affects" } end)() or nil,
    has_pane(caps, "group") and (function() active_panes.group = true; return { type = "pane", name = "group", size = group_size } end)() or nil,
  })

  local row_children = compact_children({
    (#left_children > 0) and { type = "column", size = left_size, children = left_children } or nil,
    { type = "column", children = center_children },
    (#right_children > 0) and { type = "column", size = right_size, children = right_children } or nil,
  })

  rune.ui.layout({
    type = "column",
    children = {
      { type = "row", children = row_children },
      { type = "input" },
      { type = "bar", name = "status" },
    },
  })

  for key, panes in pairs(toggles) do
    rune.bind(key, function()
      for _, pane in ipairs(panes) do
        if active_panes[pane] then
          rune.pane.toggle(pane)
        end
      end
    end)
  end

  rune.bind("f12", function()
    local ok, expanded = pcall(M.toggle_events_expand)
  end)
end
return M