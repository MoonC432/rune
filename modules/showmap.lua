-- ~/.config/rune/modules/showmap.lua
-- Native Rune port of Pwar / AardNaricain's Aardwolf Showmap plugin

local M = {}
local areas = require("modules.showmap_data")

local current_zone = ""
local vi_mode = false

local function clean_html(s)
  return tostring(s or ""):gsub("<[^>]+>", ""):match("^%s*(.-)%s*$")
end

local function find_area(query)
  if not query or query == "" then return nil end
  local q = query:lower()

  for _, entry in ipairs(areas) do
    if entry.arid:lower() == q or clean_html(entry.name):lower() == q then
      return entry
    end
  end

  local matches = {}
  for _, entry in ipairs(areas) do
    if entry.arid:lower():find(q, 1, true) or clean_html(entry.name):lower():find(q, 1, true) then
      table.insert(matches, entry)
    end
  end

  if #matches == 1 then
    return matches[1]
  end
  return nil, matches
end

local function print_area(entry)
  local title = clean_html(entry.name)
  local range = (entry.min ~= "" and entry.max ~= "" and tonumber(entry.min))
    and string.format(" [Lv %s-%s]", entry.min, entry.max)
    or ""

  rune.echo(rune.style.bold(rune.style.cyan(
    string.format("=== %s (runto %s)%s ===", title, entry.arid, range)
  )))

  if not entry.links or #entry.links == 0 then
    rune.echo("  (No external map links listed)")
    return
  end

  for _, link in ipairs(entry.links) do
    local is_vi = link.label:find("(VI)", 1, true) ~= nil
    if vi_mode or not is_vi then
      rune.echo(string.format("  %-24s : %s", link.label, link.url))
    end
  end
end

local function lookup_and_print(query)
  if not query or query == "" then
    rune.echo(rune.style.yellow("[Showmap] No current zone detected yet—move once or type: showmap <area>"))
    return
  end

  local exact, matches = find_area(query)
  if exact then
    print_area(exact)
  elseif not matches or #matches == 0 then
    rune.echo(rune.style.red("[Showmap] No maps found matching: " .. query))
  else
    rune.echo(rune.style.bold(string.format("[Showmap] %d matching areas:", #matches)))
    for _, entry in ipairs(matches) do
      rune.echo(string.format("  %-14s - %s (Lv %s-%s)", entry.arid, clean_html(entry.name), entry.min, entry.max))
    end
  end
end

local function open_in_browser(target)
  if not target or target == "" then
    rune.echo(rune.style.yellow("[Showmap] Move one room first or type: openmap <area>"))
    return
  end

  if target:lower() == "bootcamp" then
    os.execute("xdg-open 'https://aardwolfboot.com' >/dev/null 2>&1 &")
    rune.echo(rune.style.green("[Showmap] Opening Boot Clan Hall map in browser..."))
    return
  end

  local entry = find_area(target)
  if entry and entry.links and entry.links[1] then
    rune.echo(rune.style.green("[Showmap] Opening: " .. entry.links[1].url))
    os.execute(string.format("xdg-open %q >/dev/null 2>&1 &", entry.links[1].url))
  else
    rune.echo(rune.style.red("[Showmap] No map found for: " .. target))
  end
end

function M.init()
  rune.gmcp.on("Room.Info", function(data)
    if data and data.zone then
      current_zone = tostring(data.zone)
    end
  end, { name = "aard-showmap-zone" })

  -- `showmap` and `showmap <subcommand|area>`
  rune.alias.regex("^showmap(?:\\s+(.*))?$", function(m)
    local arg = (m[1] or ""):match("^%s*(.-)%s*$")
    if arg == "" then
      lookup_and_print(current_zone)
      return
    end

    local low = arg:lower()
    if low == "help" then
      rune.echo(rune.style.bold("=== Showmap Commands ==="))
      rune.echo("  showmap            - Show map links for current GMCP area")
      rune.echo("  showmap <area>     - Search map links by area name or runto keyword")
      rune.echo("  openmap [area]     - Open map directly in your browser")
      rune.echo("  showmap list       - List all indexed areas")
      rune.echo("  showmap togglevi   - Show/hide (VI) links in output")
    elseif low == "list" then
      local names = {}
      for _, entry in ipairs(areas) do
        table.insert(names, entry.arid)
      end
      table.sort(names)
      rune.echo(rune.style.cyan("[Showmap] Indexed areas (" .. #names .. "): ") .. table.concat(names, ", "))
    elseif low == "togglevi" then
      vi_mode = not vi_mode
      rune.echo(rune.style.green("[Showmap] VI mode: " .. (vi_mode and "ON" or "OFF")))
    elseif low == "open" then
      open_in_browser(current_zone)
    elseif low:match("^open%s+.+$") then
      open_in_browser(arg:match("^[Oo][Pp][Ee][Nn]%s+(.+)$"))
    else
      lookup_and_print(arg)
    end
  end, { name = "aard-showmap-cmd" })

  -- `openmap` and `openmap <area>`
  rune.alias.regex("^openmap(?:\\s+(.*))?$", function(m)
    local arg = (m[1] or ""):match("^%s*(.-)%s*$")
    open_in_browser(arg ~= "" and arg or current_zone)
  end, { name = "aard-openmap-cmd" })
end

return M
