-- ~/.config/rune/worlds/aardwolf/manifest.lua
return {
  id = "aardwolf",
  name = "Aardwolf",
  match = function(raw)
    return type(raw) == "string" and raw:lower():find("aard", 1, true) ~= nil
  end,
  capabilities = {
    chat = true,
    map = true,
    roomchars = true,
    events = true,
    affects = true,
    group = true,
    vitals = true,
  },
}