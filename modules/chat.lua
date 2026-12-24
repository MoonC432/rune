-- ~/.config/rune/modules/chat.lua
local M = {}

function M.init(core)
  core.on("comms:message", function(msg)
    if type(msg) ~= "table" or not msg.text then return end
    if msg.kind == "party" then
      local line = rune.style.bold(rune.style.cyan(msg.text))
      rune.pane.write("chat", line)
      rune.pane.write("events", line)
    elseif msg.kind == "tell" then
      rune.pane.write("chat", rune.style.bold(rune.style.yellow(msg.text)))
    else
      rune.pane.write("chat", msg.text)
    end
  end)
end

return M