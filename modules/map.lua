local M = {}

local capturing = false
local show_in_main = false
local last_room_num = nil
local last_exits_sig = ""

local function exits_signature(exits)
  if type(exits) ~= "table" then return "" end
  local keys = {}
  for k in pairs(exits) do table.insert(keys, tostring(k)) end
  table.sort(keys)
  return table.concat(keys, ",")
end

function M.refresh(core, opts)
  opts = opts or {}
  if not core.is_connected() then return end
  show_in_main = (opts.echo_main == true)
  rune.send("map")
end

function M.init(core)
  rune.alias.exact("mmap", function()
    M.refresh(core, { echo_main = true })
  end)

  rune.trigger.regex("^.*$", function(_, ctx)
    local clean = ctx.line:clean():match("^%s*(.-)%s*$")

    if clean == "<MAPSTART>" or clean == "{BIGMAP}" then
      capturing = true
      rune.pane.clear("map")
      return show_in_main and nil or false
    end

    if clean == "<MAPEND>" or clean == "{/BIGMAP}" then
      capturing = false
      local keep = show_in_main
      show_in_main = false
      return keep and nil or false
    end

    if capturing and core.is_prompt_line(clean) then
      capturing = false
      show_in_main = false
      return
    end

    if capturing then
      rune.pane.write("map", ctx.line:raw())
      return show_in_main and nil or false
    end
  end, { name = "aard-map-capture" })

  -- Open/close door triggers (silent refresh to map pane)
  local door_patterns = {
    "^You open the door\\.",
    "^You close the door\\.",
    "closes the .+\\.$",
  }
  for i, pat in ipairs(door_patterns) do
    rune.trigger.regex(pat, function()
      M.refresh(core, { echo_main = false })
    end, { name = "aard-door-map-" .. i })
  end

  -- GMCP Room.Info fallback when exits mutate in the same room
  rune.gmcp.on("Room.Info", function(data)
    if type(data) ~= "table" then return end
    local sig = exits_signature(data.exits)
    if last_room_num ~= nil and data.num == last_room_num and sig ~= "" and sig ~= last_exits_sig then
      M.refresh(core, { echo_main = false })
    end
    last_room_num = data.num
    last_exits_sig = sig
  end, { name = "aard-gmcp-room-exits" })
end

return M