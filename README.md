# Rune MUD Client — Modular Setup (Aardwolf Included)

Ergonomic 3-column HUD, GMCP vitals/group/chat routing, live affect tracking, auto-scaling spell roles, and numpad navigation for **Rune MUD Client**—structured so shared UI modules stay decoupled from game-specific adapters.

---

## 1. File Structure

Copy this config into your Rune config directory (`~/.config/rune/` on Linux/macOS, or `%APPDATA%\rune\` on Windows):

```text
~/.config/rune/
├── init.lua                    # Bootstrapper, /reload cache clear, adapter + profile merge
├── .gitignore                  # Ignores local runtime state (store.json, state/)
├── README.md                   # This setup guide
├── modules/
│   ├── core.lua                # Event bus, capability registry, state_file(), profile merge
│   ├── layout.lua              # Capability-aware 3-column layout & F1–F4 toggles
│   ├── status.lua              # Schema-driven vitals/status bar
│   ├── affects.lua             # Active buffs, timers & skill/spell modifiers pane
│   ├── chat.lua                # Channel/tell/gtell consumer
│   ├── events.lua              # INFO/events consumer
│   ├── group.lua               # Group roster & HP gauges
│   ├── map.lua                 # Side-pane map capture & room/exit refresh
│   └── doctor.lua              # `ui doctor` runtime diagnostic command
├── worlds/
│   ├── _template/              # Starter manifest + adapter for porting other MUDs
│   └── aardwolf/
│       ├── manifest.lua        # Identity matcher & capability declarations
│       └── adapter.lua         # GMCP hooks, triggers, aff/saff sync, bus emitters
└── profiles/
    └── aardwolf/
        ├── _default/           # Shared defaults (e.g., layout.lua overrides)
        └── <character>/        # Per-character overrides (gitignored if local/private)
```

> **Tip for multiple MUDs:** Keep isolated configs or worlds per server, or set `RUNE_GAME=<world_id>` / launch with:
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

_(Note: After enabling GMCP or changing subscriptions in `worlds/aardwolf/adapter.lua`, restart Rune once so GMCP negotiates cleanly on login.)_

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

## 4. Layout Overview (`modules/layout.lua`)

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

- **`F1`** — Toggle `chat` + `map` + `roomchars`
- **`F2`** — Toggle `affects`
- **`F3`** — Toggle `events`
- **`F4`** — Toggle `group`

---

## 5. Controls, Quick Roles & Custom Aliases

### Navigation

- **Numpad `8 / 2 / 6 / 4` (NumLock ON):** Move `n / s / e / w`
- **Numpad `9 / 3`:** Move `u / d`
- **Numpad `5` / `0`:** `look` / `scan`
- **Compact Speedwalk (`nnsse`, `3n2e1u`):** Automatically expands into `run <path>` (ignores real English words like `news`, `send`, `used`).

### Auto-Scaling Combat & Utility Binds (`Alt+1` – `Alt+0`)

Run **`spells`** once after logging in or training new spells so `Alt+1`–`Alt+4` automatically pick your strongest practiced (`> 1%`) spells:

- **`Alt+1`** — Strongest practiced attack spell (`magic missile` -> `burning hands` -> `fireball` -> etc.)
- **`Alt+2`** — Strongest practiced debuff (`chill touch`, `web`, `blindness`, `curse`, etc.)
- **`Alt+3`** — Smart Buff-Up (casts your next practiced defensive buff not currently active in `affects`)
- **`Alt+4`** — Strongest practiced heal spell (falls back to `quaff heal` if none practiced)
- **`Alt+5` / `Alt+6`** — `quaff heal` / `quaff mana`
- **`Alt+7` / `Alt+8` / `Alt+9`** — `consider all` / `scan` / `where`
- **`Alt+0`** — Emergency `recall`

### Custom Commands & Diagnostics

- **Side-pane `map`** — Captures `<MAPSTART>`/`{BIGMAP}` blocks into the `map` pane and refreshes on door/exit changes (main `output` stays clean).
- **`spells` / `aff` / `saff` / `time`** — Syncs practiced spells, active buffs/modifiers, and in-game MUD time into the UI.
- **`ui doctor`** — Prints active `config_root`, `game`, `character`, `adapter`, `capabilities`, and GMCP keys to `events`.
- **`/reload`** — Reloads `init.lua`, `modules/*`, and `worlds/*` live without disconnecting.

---

## 6. Adding Another MUD & Repo Hygiene

1. Copy `worlds/_template/` to `worlds/<your_mud>/`.
2. Set `id`, `name`, `match(raw)`, and `capabilities` in `manifest.lua`.
3. Implement `is_prompt_line(clean)`, `sync_on_connect(core)`, and `init(core)` in `adapter.lua`, emitting normalized bus events (`status:*`, `comms:message`, `events:push`, `affects:*`, `group:update`, `room:info`, `map:capture`).

If `store.json` was tracked in Git prior to this refactor, untrack it before your next commit:

```bash
git rm --cached store.json
```
