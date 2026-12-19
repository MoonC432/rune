-- ~/.config/rune/modules/chat.lua
local M = {}

function M.init(_)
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
end

return M