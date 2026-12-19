local M = {}

local buckets = { players = {}, npcs = {}, items = {} }

local function render()
  rune.pane.clear("roomchars")

  for _, line in ipairs(buckets.players) do
    rune.pane.write("roomchars", rune.style.bold(rune.style.cyan(" [P] " .. line)))
  end

  for _, line in ipairs(buckets.npcs) do
    if line:find("(Quest)", 1, true) then
      rune.pane.write("roomchars", rune.style.bold(rune.style.green(" [Q] " .. line)))
    else
      rune.pane.write("roomchars", rune.style.yellow(" [M] " .. line))
    end
  end

  if #buckets.items > 0 then
    if (#buckets.players + #buckets.npcs) > 0 then
      rune.pane.write("roomchars", " --------------------")
    end
    for _, line in ipairs(buckets.items) do
      rune.pane.write("roomchars", " [I] " .. line)
    end
  end

  if (#buckets.players + #buckets.npcs + #buckets.items) == 0 then
    rune.pane.write("roomchars", " (Empty room)")
  end
end

local function attach_block_capture(core, cfg)
  local active = false
  rune.trigger.regex("^.*$", function(_, ctx)
    local clean = ctx.line:clean()

    if clean:find(cfg.open_tag, 1, true) then
      active = true
      cfg.reset()
      return false
    end

    if clean:find(cfg.close_tag, 1, true) or (active and core.is_prompt_line(clean)) then
      active = false
      render()
      return clean:find(cfg.close_tag, 1, true) and false or nil
    end

    if active then
      local trimmed = clean:match("^%s*(.-)%s*$")
      if trimmed ~= "" then cfg.on_line(trimmed) end
      return false
    end
  end, { name = cfg.name })
end

function M.init(core)
  attach_block_capture(core, {
    name = "aard-roomchars-capture",
    open_tag = "{roomchars}",
    close_tag = "{/roomchars}",
    reset = function() buckets.players, buckets.npcs = {}, {} end,
    on_line = function(trimmed)
      if trimmed:find("(Player)", 1, true) then
        table.insert(buckets.players, (trimmed:gsub("^%(Player%)%s*", "")))
      else
        table.insert(buckets.npcs, trimmed)
      end
    end,
  })

  attach_block_capture(core, {
    name = "aard-roomobjs-capture",
    open_tag = "{roomobjs}",
    close_tag = "{/roomobjs}",
    reset = function() buckets.items = {} end,
    on_line = function(trimmed) table.insert(buckets.items, trimmed) end,
  })
end

return M