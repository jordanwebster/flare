<div align="center">

<img src="docs/icon.png" width="128" alt="Flare icon">

# Flare

**A fast, native, keyboard-first launcher for macOS.**

Jump to any app, folder, or System Settings pane in a couple of keystrokes.

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-1d1622)](#install)
[![Swift 6](https://img.shields.io/badge/Swift-6-ff7430)](Package.swift)
[![MIT license](https://img.shields.io/badge/license-MIT-ff2453)](LICENSE)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/home-dark.jpg">
  <img src="docs/home-light.jpg" width="820" alt="Flare showing suggested apps, folders, and settings">
</picture>

</div>

## Why Flare

- **It learns where you go.** Results are ranked by how often and how recently you open them. If you use [zoxide](https://github.com/ajeetdsouza/zoxide), Flare learns from your terminal habits too.
- **Folders come first.** Open a project in Finder, your terminal, or your editor, or browse your whole disk without touching the mouse.
- **Settings are one search away.** Type `night shift`, `dns`, or `dark mode` and go straight there.
- **It doesn't use Spotlight.** Flare keeps its own small index, so it works with Spotlight indexing turned off.
- **It's private.** Flare makes no network requests and has no analytics or accounts.
- **It's small.** AppKit and Swift, with no third-party dependencies.

## A closer look

<table>
<tr>
<td width="50%"><img src="docs/search.jpg" alt="Searching for “so” across folders, settings, and apps"></td>
<td width="50%"><img src="docs/browse.jpg" alt="Browsing the contents of a Projects folder"></td>
</tr>
<tr>
<td align="center"><b>Search everything at once.</b><br>Combine words to narrow a path: <code>aurora web</code></td>
<td align="center"><b>Browse by path.</b><br>Start with <code>~/</code> or <code>/</code>, then press <kbd>⇥</kbd> to go deeper</td>
</tr>
</table>

## Install

Flare needs macOS 14 or later and runs on Apple silicon and Intel Macs.

```bash
brew install --cask jordanwebster/tap/flare
```

Or download the disk image from the [latest release](https://github.com/jordanwebster/flare/releases/latest) and drag Flare to Applications.

Open Flare, then choose **Launch at Login** from its menu bar icon to start it whenever you log in.

### Give Flare ⌘Space

Spotlight uses <kbd>⌘</kbd><kbd>Space</kbd> by default. To hand it over:

1. Open **System Settings → Keyboard → Keyboard Shortcuts → Spotlight**.
2. Turn off **Show Spotlight search**.
3. Choose **Reload Index & Config** from Flare's menu bar icon.

Or keep Spotlight where it is and set a different `launcher_hotkey` in the [configuration](#configuration).

### Permissions

macOS asks before Flare can look inside folders such as Desktop, Documents, and Downloads, which it needs in order to list the folders within them. It also asks the first time Flare opens a Ghostty tab or switches between light and dark mode.

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| <kbd>↵</kbd> | Open the app, folder, or setting |
| <kbd>⌘</kbd><kbd>↵</kbd> | Open a folder in your terminal, or show an app in Finder |
| <kbd>⌥</kbd><kbd>↵</kbd> | Open a folder in your editor |
| <kbd>⇥</kbd> or <kbd>→</kbd> | Browse into a folder |
| <kbd>⌘</kbd><kbd>C</kbd> | Copy the path |
| <kbd>⌘</kbd><kbd>Q</kbd> | Quit the selected app |
| <kbd>⌘</kbd><kbd>1</kbd>–<kbd>9</kbd> | Open a result directly (hold <kbd>⌘</kbd> to see the numbers) |
| <kbd>↑</kbd><kbd>↓</kbd>, <kbd>⌃</kbd><kbd>P</kbd>/<kbd>N</kbd>, <kbd>⌃</kbd><kbd>K</kbd>/<kbd>J</kbd> | Move the selection |
| <kbd>⌃</kbd><kbd>W</kbd>, <kbd>⌃</kbd><kbd>U</kbd> | Delete a word, or clear the search |
| <kbd>esc</kbd> | Close |

## Configuration

Flare creates `~/.config/flare/config.toml` the first time it runs and reloads it whenever you save.

```toml
launcher_hotkey = "cmd+space"
terminal = "Ghostty"
editor = "Visual Studio Code"
zoxide_boost = true
show_menu_bar_icon = true

[folders]
pinned = ["~", "~/Documents", "~/Downloads", "/Applications"]
roots = ["~:2", "~/Projects:3"]   # folder:depth
ignore = ["node_modules", ".git", "target"]

[hotkeys]
"hyper+s" = "Safari"
"hyper+t" = { app = "Ghostty", toggle = false }
```

- **Terminal:** any terminal app that can open a folder works. With [Ghostty](https://ghostty.org) 1.4 or later, Flare opens a new tab in your current window.
- **Editor:** any app name, or `nvim` to open Neovim in Ghostty.
- **App hotkeys:** press once to focus or launch an app, and again to hide it. Set `toggle = false` to turn off hiding. `hyper` means <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⇧</kbd><kbd>⌘</kbd> together.

## Development

You need Xcode 16 or later and [just](https://just.systems) (`brew install just`).

```bash
just           # list every recipe
just test      # run the tests
just build     # build build/Flare.app
just install   # build, install to ~/Applications, and start it
```

Builds are signed with your Developer ID or Apple Development certificate if you have one. Without one they are signed ad hoc, which works, but macOS will ask for folder permissions again after every rebuild. Set `SIGN_ID` to choose a certificate yourself.

## License

[MIT](LICENSE) © Jordan Webster
