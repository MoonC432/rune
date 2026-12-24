-- ~/.config/rune/modules/map.lua
local M = {}

local capturing = false
local last_room_id = nil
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
  core.emit("map:refresh_requested", opts)
end

function M.init(core)
  core.on("map:refresh_requested", function(opts)
    local adapter = core.get_adapter and core.get_adapter()
    if adapter and type(adapter.request_map) == "function" then
      adapter.request_map(core, opts)
    elseif core.is_connected() then
      rune.send("map")
    end
  end)

  core.on("map:capture", function(ev)
    if type(ev) ~= "table" then return end

    if ev.action == "start" then
      capturing = true
      rune.pane.clear("map")
    elseif ev.action == "end" or ev.action == "prompt" then
      capturing = false
    elseif ev.action == "line" and capturing and ev.raw then
      rune.pane.write("map", ev.raw)
    end
  end)

  core.on("room:info", function(info)
    if type(info) ~= "table" then return end
    local sig = exits_signature(info.exits)
    if last_room_id ~= nil and info.id == last_room_id and sig ~= "" and sig ~= last_exits_sig then
      M.refresh(core, { reason = "exits_changed" })
    end
    last_room_id = info.id
    last_exits_sig = sig
  end)
end

return M