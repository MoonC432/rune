# Rune MUD Client — Aardwolf Setup

Ergonomic 3-column HUD, GMCP vitals/group/chat routing, live affect tracking, auto-scaling spell roles, and numpad navigation for **Aardwolf MUD** (`aardmud.org:4000`) on **Rune MUD Client**.

---

## 1. File Structure

Copy these files into your Rune config directory (`~/.config/rune/` on Linux/macOS, or `%APPDATA%\rune\` on Windows):

```text
~/.config/rune/
├── init.lua       # 3-column layout, pane sizes, and F1–F4 sidebar toggles
├── aardwolf.lua   # GMCP handlers, triggers, status gauges, smart spell roles, numpad binds
└── README.md      # This setup guide
```

> **Tip for multiple MUDs:** To keep Aardwolf isolated from other MUDs on a new device, put these files in `~/.config/rune-aardwolf/` and launch with:
> `rune --config-dir ~/.config/rune-aardwolf aardmud.org 4000`

---

## 2. In-Game Aardwolf Commands (Run Once per Character)

Most Aardwolf protocol and tag settings are saved server-side on your character, **except** a few tag toggles that reset or must be enabled once so Rune's triggers and GMCP handlers can route panes cleanly:

```text
tags maptags on
tags bigmap off
tags roomchars on
tags roomobjs on
tags afftags on
tags chantags on
automap on
protocols gmcp on
```

_(Note: After enabling GMCP or changing subscriptions in `aardwolf.lua`, restart Rune once so GMCP negotiates cleanly on login.)_

---

## 3. Terminal Setup (Alacritty — Separate Numpad from Arrow Keys)

To keep **Up/Down arrows** on command history while **Numpad keys (NumLock ON)** control movement without typing digits into the input box, add these bindings to `~/.config/alacritty/alacritty.toml`:

```toml
# Numpad (NumLock ON) -> Ctrl+Shift+F1..F8 (leaves Alt+0..9 and F1..F12 free for combat)
[[keyboard.bindings]]
key = "Numpad8"
chars = "\u001b[1;6P" # Ctrl+Shift+F1 -> North

[[keyboard.bindings]]
key = "Numpad2"
chars = "\u001b[1;6Q" # Ctrl+Shift+F2 -> South

[[keyboard.bindings]]
key = "Numpad6"
chars = "\u001b[1;6R" # Ctrl+Shift+F3 -> East

[[keyboard.bindings]]
key = "Numpad4"
chars = "\u001b[1;6S" # Ctrl+Shift+F4 -> West

[[keyboard.bindings]]
key = "Numpad9"
chars = "\u001b[15;6~" # Ctrl+Shift+F5 -> Up

[[keyboard.bindings]]
key = "Numpad3"
chars = "\u001b[17;6~" # Ctrl+Shift+F6 -> Down

[[keyboard.bindings]]
key = "Numpad5"
chars = "\u001b[18;6~" # Ctrl+Shift+F7 -> Look

[[keyboard.bindings]]
key = "Numpad0"
chars = "\u001b[19;6~" # Ctrl+Shift+F8 -> Scan
```

_(Optional — Linux X11 Mouse Wheel Scroll: Install `imwheel` and map `WheelUp`/`WheelDown` to `Page_Up`/`Page_Down` for `^Alacritty$` if you want mouse wheel scrolling in Rune's output pane instead of command history.)_

---

## 4. Layout Overview (`init.lua`)

```text
+--------------------+----------------------------------+--------------------+

|       chat         |             events               |      affects       |
|  (channels/tells/  +----------------------------------+  (active buffs +   |
|   gtell highlights)|                                  |   skill/spell mods)|
+----------+---------+             output               +--------------------+

|   map    |roomchars|       (main room & combat)       |       group        |
| (ASCII)  |[P][M][I]|                                  |  (party HP bars)   |
+----------+---------+----------------------------------+--------------------+

| > input                                                                    |
+----------------------------------------------------------------------------+

| HP [████] | MP [████] | MV [████] | TNL | QT | H/T | Target [███] | Time   |
+----------------------------------------------------------------------------+
```

### Layout Toggle Keys

- **`F1`** — Toggle Left Column (`chat` + `map` + `roomchars`)
- **`F2`** — Toggle Right Combat Column (`affects` + `group`)
- **`F3`** — Toggle Top `events` Strip
- **`F4`** — Toggle `group` Pane Only

---

## 5. Controls, Quick Roles & Custom Aliases (`aardwolf.lua`)

### Navigation

- **Numpad `8 / 2 / 6 / 4` (NumLock ON):** Move `n / s / e / w`
- **Numpad `9 / 3`:** Move `u / d`
- **Numpad `5` / `0`:** `look` / `scan`
- **Compact Speedwalk (`nnsse`, `3n2e1u`):** Automatically expands into `run <path>` (ignores real English words like `news`, `send`, `used`).

### Auto-Scaling Combat & Utility Binds (`Alt+1` – `Alt+0`)

Run **`spells`** once after logging in or training new spells so `Alt+1`–`Alt+4` automatically pick your strongest practiced (`> 1%`) spells:

- **`Alt+1`** — Strongest practiced attack spell (`magic missile` → `burning hands` → `fireball` → etc.)
- **`Alt+2`** — Strongest practiced debuff (`chill touch`, `web`, `blindness`, `curse`, etc.)
- **`Alt+3`** — Smart Buff-Up (casts your next practiced defensive buff not currently active in `affects`)
- **`Alt+4`** — Strongest practiced heal spell (falls back to `quaff heal` if none practiced)
- **`Alt+5` / `Alt+6`** — `quaff heal` / `quaff mana`
- **`Alt+7` / `Alt+8` / `Alt+9`** — `consider all` / `scan` / `where`
- **`Alt+0`** — Emergency `recall`

### Custom In-Game Commands

- **`mmap`** — Prints the full map in **both** the main `output` window and the `map` pane.
- **`spells` / `aff` / `saff` / `time`** — Syncs practiced spells, active buffs/modifiers, and in-game MUD time into the UI.
- **`/reload`** — Reloads `init.lua` and `aardwolf.lua` live without disconnecting.
