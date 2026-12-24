-- ~/.config/rune/worlds/_template/manifest.lua
return {
  id = "template",
  name = "Example MUD",
  match = function(raw)
    return false
  end,
  capabilities = {
    chat = true,
    map = false,
    roomchars = false,
    events = true,
    affects = false,
    group = false,
    vitals = true,
  },
}