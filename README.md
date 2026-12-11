# Flare

Fast, minimal, native macOS launcher for jumping straight to **apps**, **directories**, **System Settings panes**, and **Hyper-key app toggles** — with zero Spotlight/`mds` dependency.

## Features

- **Unified root search:** `documents` puts `~/Documents` at #1; `applications` puts `/Applications` at #1; `light mode` / `dark mode` / `displays` / `night shift` work directly from root search.
- **Zoxide-inspired ranking:** multi-token path matching (`amux notes`, `amux cr`), own time-decayed frecency DB (`~/.local/state/flare/frecency.json`), plus filtered, log-scaled `zoxide` boost (and `zoxide add` when opening a folder in Ghostty).
- **Keyboard-first directory actions:**
  - `↵` — Open folder in **Finder** (or launch/focus app, open Settings pane, apply Light/Dark mode)
  - `⌘↵` — Open folder in a **new Ghostty tab** (via Ghostty's AppleScript API), or reveal app in Finder
  - `⌥↵` — Open folder in configured editor
  - `⇥` / `→` — Drill directly into highlighted directory (`⌫` pops up a level)
  - `~/` or `/` — Live filesystem path completion anywhere on disk
  - `⌘C` — Copy path
  - `⌘Q` — Quit running app
  - `⌘1`–`⌘9` — Instant jump to row 1–9
  - `⌃N`/`⌃P`, `⌃J`/`⌃K`, `⌃W`, `⌃U` — Emacs/Vim navigation & line editing
- **Hyper-key app toggles:** built-in Carbon `RegisterEventHotKey` bindings (`hyper+a/s/d/f`) that focus/launch an app or hide it if already frontmost.

## Build & Install

```bash
make test                # run FlareCore unit tests
make install             # build release + install ~/Applications/Flare.app
make install-launchagent # install + auto-start on login
```

## Configuration

Config lives at `~/.config/flare/config.toml` (auto-created on first run, live-reloaded on save):

```toml
launcher_hotkey = "cmd+space"
terminal = "Ghostty"
editor = "Visual Studio Code"
zoxide_boost = true
show_menu_bar_icon = true

[hotkeys]
"hyper+a" = "Amux"
"hyper+s" = "Ghostty"
# "hyper+d" = ""
"hyper+f" = "Google Chrome"
```

## Freeing `⌘Space` from Spotlight

1. Open **System Settings → Keyboard → Keyboard Shortcuts → Spotlight** and uncheck **Show Spotlight search**.
2. Optionally hide the menu bar icon in **System Settings → Control Center → Spotlight**.
3. Click **Reload Index & Config** from Flare's menu bar flame icon (or restart Flare).
