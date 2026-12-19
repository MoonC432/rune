local M = {}

function M.init(_)
  rune.trigger.starts("INFO:", function(_, ctx)
    rune.pane.write("events", ctx.line:raw())
    return false
  end, { name = "aard-event-info" })

  rune.trigger.regex("^\\{/?room(?:chars|objs)\\}\\s*$", function()
    return false
  end, { name = "aard-gag-roomtags" })
end

return M