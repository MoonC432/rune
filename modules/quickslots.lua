local M = {}

local DIGITS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }
local BANKS = {
  A = { prefix = "alt+",       label = "Alt" },
  B = { prefix = "ctrl+",      label = "Ctrl" },
  C = { prefix = "ctrl+shift+", label = "Ctrl+Shift" }, -- safer than alt+ctrl+<digit> in Alacritty
}

local slots = { A = {}, B = {}, C = {} }
local marked_target = nil

local function save(core)
  local path = core.state_file("quickslots")
  local fh, err = io.open(path, "w")
  if not fh then
    rune.echo(rune.style.cyan("[QuickSlot] Save failed: " .. tostring(err)))
    return
  end
  fh:write("return {\n")
  for bank in pairs(BANKS) do
    fh:write(string.format("  %s = {\n", bank))
    for _, d in ipairs(DIGITS) do
      local cmd = slots[bank][d]
      if cmd and cmd ~= "" then
        fh:write(string.format("    [%q] = %q,\n", d, cmd))
      end
    end
    fh:write("  },\n")
  end
  fh:write("}\n")
  fh:close()
end

local function load(core)
  slots = { A = {}, B = {}, C = {} }
  local chunk = loadfile(core.state_file("quickslots"))
  if not chunk then return end
  local ok, data = pcall(chunk)
  if not ok or type(data) ~= "table" then return end
  for bank in pairs(BANKS) do
    if type(data[bank]) == "table" then
      for _, d in ipairs(DIGITS) do
        local v = data[bank][d]
        if type(v) == "string" and v ~= "" then slots[bank][d] = v end
      end
    end
  end
end

local function resolve(raw)
  if not raw or raw == "" then return nil end
  if raw:find("{target}", 1, true) then
    return (raw:gsub("{target}", marked_target or "self"))
  end
  return raw
end

function M.init(core)
  load(core)

  core.on_identity_change(function(game, character)
    load(core)
    rune.echo(rune.style.cyan(string.format("[QuickSlot] Loaded %s/%s.lua", game, character)))
  end)

  for bank, info in pairs(BANKS) do
    for _, d in ipairs(DIGITS) do
      rune.bind(info.prefix .. d, function()
        local cmd = resolve(slots[bank][d])
        if cmd then rune.send(cmd) end
      end)
    end
  end

  local function hook_char(data)
    if type(data) == "table" then
      local name = data.name or data.char or data.character
      if name then core.set_character(name) end
    end
  end
  rune.gmcp.on("Char.Vitals", hook_char, { name = "aard-qs-vitals" })
  rune.gmcp.on("Char.Status", hook_char, { name = "aard-qs-status" })

  rune.alias.regex("^charname\\s+(.+)$", function(m)
    core.set_character(m[1])
    save(core)
  end, { name = "aard-qs-charname" })

  rune.alias.regex("^m(?:\\s+(.+))?$", function(m)
    local arg = (m[1] or ""):match("^%s*(.-)%s*$")
    if arg == "" then
      rune.echo(rune.style.cyan("[Mark] " .. (marked_target or "self")))
    elseif arg:lower() == "clear" or arg:lower() == "self" then
      marked_target = nil
      rune.echo(rune.style.cyan("[Mark] Cleared -> self"))
    else
      marked_target = arg
      rune.echo(rune.style.cyan("[Mark] -> " .. marked_target))
    end
  end, { name = "aard-qs-mark" })

  rune.alias.regex("^slot\\s+([a-cA-C])\\s*([0-9])\\s+(.+)$", function(m)
    local bank, d, cmd = m[1]:upper(), m[2], m[3]
    slots[bank][d] = cmd
    save(core)
    rune.echo(rune.style.cyan(string.format("[QuickSlot] %s%s -> %s", bank, d, cmd)))
  end, { name = "aard-qs-set" })

  rune.alias.regex("^slotclear\\s+([a-cA-C])\\s*([0-9])$", function(m)
    slots[m[1]:upper()][m[2]] = nil
    save(core)
  end, { name = "aard-qs-clear" })

  rune.alias.regex("^slots(?:\\s+([a-cA-C]))?$", function(m)
    local order = m[1] and { m[1]:upper() } or { "A", "B", "C" }
    for _, bank in ipairs(order) do
      local info = BANKS[bank]
      rune.echo(rune.style.bold(string.format("=== Bank %s (%s0..9) ===", bank, info.prefix)))
      for _, d in ipairs(DIGITS) do
        local val = slots[bank][d]
        if m[1] or val then
          rune.echo(string.format("  %s%s : %s", bank, d, val or "(empty)"))
        end
      end
    end
  end, { name = "aard-qs-list" })
end

return M