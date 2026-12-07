-- ~/.config/rune/init.lua
-- Ergonomic layout:
--   Left (width 56):   chat (top) + [map | roomchars] side-by-side (bottom-left)
--   Center:            events (compact top strip) + output (main combat/room scroll)
--   Right (width 34):  affects (top-right buffs) + group (bottom-right party stats)

rune.ui.layout({
  type = "column",
  children = {
    {
      type = "row",
      children = {
        -- LEFT COLUMN: Chat (top) + Map & Roomchars side-by-side (bottom-left)
        {
          type = "column",
          size = 56,
          children = {
            { type = "pane", name = "chat" },
            {
              type = "row",
              size = 24,
              children = {
                { type = "pane", name = "map", size = 32 },
                { type = "pane", name = "roomchars" },
              },
            },
          },
        },

        -- CENTER COLUMN: Compact Events strip (top) + Main Output (center)
        {
          type = "column",
          children = {
            { type = "pane", name = "events", size = 5, border = "horizontal" },
            { type = "pane", name = "output", border = "none" },
          },
        },

        -- RIGHT COLUMN: Combat Status (Active Buffs top + Group Party Stats bottom)
        {
          type = "column",
          size = 34,
          children = {
            { type = "pane", name = "affects" },
            { type = "pane", name = "group", size = 14 },
          },
        },
      },
    },
    { type = "input" },
    { type = "bar", name = "status" },
  },
})

-- F1: Toggle Left Column (Chat + Map + Roomchars)
rune.bind("f1", function()
  rune.pane.toggle("chat")
  rune.pane.toggle("map")
  rune.pane.toggle("roomchars")
end)

-- F2: Toggle Right Combat Column (Affects + Group)
rune.bind("f2", function()
  rune.pane.toggle("affects")
  rune.pane.toggle("group")
end)

-- F3: Toggle Top Events Strip
rune.bind("f3", function()
  rune.pane.toggle("events")
end)

-- F4: Toggle Group Pane Only
rune.bind("f4", function()
  rune.pane.toggle("group")
end)

-- Load Aardwolf scripts
package.loaded["aardwolf"] = nil
require("aardwolf")
