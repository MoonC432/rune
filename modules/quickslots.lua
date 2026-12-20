-- ~/.config/rune/modules/quickslots.lua
local M = {}

local DIGITS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }
local BANKS = {
  A = { prefix = "alt+",        label = "Alt" },
  B = { prefix = "ctrl+",       label = "Ctrl" },
  C = { prefix = "ctrl+shift+", label = "Ctrl+Shift" },
}

local slots = { A = {}, B = {}, C = {} }
local marked_target = nil

local function join_path(dir, file)
  local sep = (package.config and package.config:sub(1, 1)) or "/"
  dir = tostring(dir or ""):gsub("[/\\]+$", "")
  file = tostring(file or ""):gsub("^[/\\]+", "")
  if dir == "" then return file end
  return dir .. sep .. file
end

local function profile_slots_path(core, create_dir)
  if not core then return nil end
  core.detect_game()
  core.detect_character()
  local dir = core.profile_dir(nil, create_dir)
  if not dir or dir == "" then return nil end
  return join_path(dir, "quickslots.lua")
end


local function read_slots_table(path)
  if not path then return nil end
  local chunk = loadfile(path)
  if not chunk then return nil end
  local ok, data = pcall(chunk)
  if not ok or type(data) ~= "table" then return nil end
  return data
end

local function save(core)
  local path = profile_slots_path(core, true)
  if not path then
    rune.echo(rune.style.yellow(string.format(
      "[QuickSlot] Waiting for world/character identity (world=%s, char=%s). Type `sendgmcp` or `charname <name>`.",
      tostring(core and core.get_game()), tostring(core and core.get_character())
    )))
    return false
  end

  local fh, err = io.open(path, "w")
  if not fh then
    rune.echo(rune.style.red("[QuickSlot] Save failed: " .. tostring(err)))
    return false
  end

  fh:write("return {\n")
  for _, bank in ipairs({ "A", "B", "C" }) do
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
  return true
end

-- Reads profiles/<world>/<character>/quickslots.lua (creates an empty file if missing)
local function load_or_create(core)
  slots = { A = {}, B = {}, C = {} }
  local path = profile_slots_path(core, false)
  if not path then return false end

  local data = read_slots_table(path)
  if not data then
    -- Create initial empty profile file on disk so profiles/<world>/<character>/quickslots.lua exists
    save(core)
    return true
  end

  for bank in pairs(BANKS) do
    if type(data[bank]) == "table" then
      for _, d in ipairs(DIGITS) do
        local v = data[bank][d]
        if type(v) == "string" and v ~= "" then
          slots[bank][d] = v
        end
      end
    end
  end
  return true
end

local function resolve(raw)
  if not raw or raw == "" then return nil end
  if raw:find("{target}", 1, true) then
    return (raw:gsub("{target}", marked_target or "self"))
  end
  return raw
end

function M.init(core)
  core.detect_game()

  -- Load immediately if world + character are already known
  if core.has_identity() then
    load_or_create(core)
  end

  -- Auto-load or create profiles/<world>/<character>/quickslots.lua whenever identity resolves
  core.on_identity_change(function(game, character)
    if load_or_create(core) then
      rune.echo(rune.style.cyan(string.format("[QuickSlot] Active: profiles/%s/%s/quickslots.lua", game, character)))
    end
  end)

  -- Bind Bank A (Alt+0..9), Bank B (Ctrl+0..9), Bank C (Ctrl+Shift+0..9)
  for bank, info in pairs(BANKS) do
    for _, d in ipairs(DIGITS) do
      rune.bind(info.prefix .. d, function()
        local cmd = resolve(slots[bank][d])
        if cmd then rune.send(cmd) end
      end)
    end
  end

  -- Auto-detect character name via GMCP Char.Base (plus Vitals/Status if present)
  local function hook_char(data)
    if type(data) == "table" then
      local name = data.name or data.char or data.character
      if name then
        core.detect_game()
        core.set_character(name)
      end
    end
  end
  rune.gmcp.on("Char.Base", hook_char, { name = "aard-qs-base" })
  rune.gmcp.on("Char.Vitals", hook_char, { name = "aard-qs-vitals" })
  rune.gmcp.on("Char.Status", hook_char, { name = "aard-qs-status" })

  -- Fallback: also detect character name from `score` output ("Name : Moonc ...")
  rune.trigger.regex("^\\s*\\|\\s+([A-Za-z]+)\\s+the\\s+.+\\|\\s*$", function(m)
    if m and m[1] then
      core.detect_game()
      core.set_character(m[1])
    end
  end, { name = "aard-qs-score-name" })

  -- Manual override if a MUD doesn't send GMCP Char.Base
  rune.alias.regex("^charname\\s+(.+)$", function(m)
    local name = type(m) == "table" and m[1] or nil
    if not name or name == "" then return end
    core.detect_game()
    core.set_character(name)
  end, { name = "aard-qs-charname" })

  -- Target marker: `m <target>`, `m clear`, `m`
  rune.alias.regex("^m(?:\\s+(.+))?$", function(m)
    local raw = type(m) == "table" and m[1] or ""
    local arg = tostring(raw or ""):match("^%s*(.-)%s*$")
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

  -- Set a slot: `slot a1 c 'magic missile'`
  rune.alias.regex("^slot\\s+([a-cA-C])\\s*([0-9])\\s+(.+)$", function(m)
    if type(m) ~= "table" then return end
    local bank = type(m[1]) == "string" and m[1]:upper() or nil
    local d = tostring(m[2] or "")
    local cmd = m[3]
    if not BANKS[bank] or not d:match("^[0-9]$") or not cmd then return end
    slots[bank][d] = cmd
    if save(core) then
      rune.echo(rune.style.cyan(string.format("[QuickSlot] %s%s -> %s", bank, d, cmd)))
    end
  end, { name = "aard-qs-set" })

  -- Clear a slot: `slotclear a1`
  rune.alias.regex("^slotclear\\s+([a-cA-C])\\s*([0-9])$", function(m)
    if type(m) ~= "table" then return end
    local bank = type(m[1]) == "string" and m[1]:upper() or nil
    local d = tostring(m[2] or "")
    if not BANKS[bank] or not d:match("^[0-9]$") then return end
    slots[bank][d] = nil
    if save(core) then
      rune.echo(rune.style.cyan(string.format("[QuickSlot] Cleared %s%s", bank, d)))
    end
  end, { name = "aard-qs-clear" })

  -- List slots (and ensure profiles/<world>/<character>/quickslots.lua exists): `slots` or `slots a`
  rune.alias.regex("^slots(?:\\s+([a-cA-C]))?$", function(m)
    if not core.has_identity() then
      rune.echo(rune.style.yellow(string.format(
        "[QuickSlot] Identity not detected yet (world=%s, char=%s). Type `sendgmcp` or `score` first.",
        tostring(core.get_game()), tostring(core.get_character())
      )))
      return
    end

    -- Ensure file exists on disk when running `slots`
    local path = profile_slots_path(core, false)
    if not read_slots_table(path) then
      save(core)
    end

    local raw = type(m) == "table" and m[1] or nil
    local bank_arg = (type(raw) == "string" and raw:match("^[a-cA-C]$")) and raw:upper() or nil
    local order = bank_arg and { bank_arg } or { "A", "B", "C" }
    rune.echo(rune.style.bold(string.format(
      "=== QuickSlots [%s / %s] ===", core.get_game(), core.get_character()
    )))
    for _, bank in ipairs(order) do
      local info = BANKS[bank]
      if info then
        rune.echo(rune.style.bold(string.format("Bank %s (%s0..9):", bank, info.prefix)))
        for _, d in ipairs(DIGITS) do
          local val = slots[bank][d]
          if bank_arg or val then
            rune.echo(string.format("  %s%s : %s", bank, d, val or "(empty)"))
          end
        end
      end
    end
  end, { name = "aard-qs-list" })
end

return M
