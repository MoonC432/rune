local M = {}

local NUMPAD_BINDS = {
  ["ctrl+shift+f1"] = "n",
  ["ctrl+shift+f2"] = "s",
  ["ctrl+shift+f3"] = "e",
  ["ctrl+shift+f4"] = "w",
  ["ctrl+shift+f5"] = "u",
  ["ctrl+shift+f6"] = "d",
  ["ctrl+shift+f7"] = "look",
  ["ctrl+shift+f8"] = "scan",
}

local SPEEDWALK_IGNORE = {
  news = true, used = true, send = true, dues = true,
  nude = true, dune = true, sewn = true,
}

function M.init(core)
  for key, cmd in pairs(NUMPAD_BINDS) do
    rune.bind(key, function()
      if core.is_connected() then rune.send(cmd) end
    end)
  end

  rune.alias.regex("^((?:\\d*[nsewud]){2,})$", function(m)
    local path = m[1]
    if SPEEDWALK_IGNORE[path:lower()] then
      rune.send(path)
      return
    end
    rune.send("run " .. path)
  end, { name = "aard-speedwalk" })
end

return M