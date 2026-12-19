-- ~/.config/rune/modules/layout.lua
-- Repeatable multi-pane layout builder and toggle binder.

local M = {}

local DEFAULT_TOGGLES = {
  f1 = { "chat", "map", "roomchars" },
  f2 = { "affects", "group" },
  f3 = { "events" },
  f4 = { "group" },
}

function M.apply(_, opts)
  opts = opts or {}
  local left_size    = opts.left_size or 56
  local map_row_size = opts.map_row_size or 24
  local map_size     = opts.map_size or 32
  local events_size  = opts.events_size or 5
  local right_size   = opts.right_size or 34
  local group_size   = opts.group_size or 14
  local toggles      = opts.toggles or DEFAULT_TOGGLES

  rune.ui.layout({
    type = "column",
    children = {
      {
        type = "row",
        children = {
          {
            type = "column",
            size = left_size,
            children = {
              { type = "pane", name = "chat" },
              {
                type = "row",
                size = map_row_size,
                children = {
                  { type = "pane", name = "map", size = map_size },
                  { type = "pane", name = "roomchars" },
                },
              },
            },
          },
          {
            type = "column",
            children = {
              { type = "pane", name = "events", size = events_size, border = "horizontal" },
              { type = "pane", name = "output", border = "none" },
            },
          },
          {
            type = "column",
            size = right_size,
            children = {
              { type = "pane", name = "affects" },
              { type = "pane", name = "group", size = group_size },
            },
          },
        },
      },
      { type = "input" },
      { type = "bar", name = "status" },
    },
  })

  for key, panes in pairs(toggles) do
    rune.bind(key, function()
      for _, pane in ipairs(panes) do
        rune.pane.toggle(pane)
      end
    end)
  end
end

return M