import Foundation

public enum SettingsCatalog {
    /// Verified macOS System Settings panes (with human-friendly search keywords)
    /// plus direct Light Mode / Dark Mode appearance actions.
    public static func allItems() -> [SearchItem] {
        var items: [SearchItem] = []

        // Direct Appearance Actions (rank #1 for "light mode" / "dark mode", with Appearance pane #2!)
        items.append(SearchItem(
            id: "action:light-mode",
            kind: .action,
            title: "Light Mode",
            subtitle: "Switch macOS appearance to Light",
            systemAction: .setLightMode,
            sfSymbol: "sun.max.fill",
            keywords: ["light", "day mode", "bright mode", "appearance", "theme"]
        ))
        items.append(SearchItem(
            id: "action:dark-mode",
            kind: .action,
            title: "Dark Mode",
            subtitle: "Switch macOS appearance to Dark",
            systemAction: .setDarkMode,
            sfSymbol: "moon.fill",
            keywords: ["dark", "night mode", "appearance", "theme"]
        ))
        items.append(SearchItem(
            id: "action:toggle-appearance",
            kind: .action,
            title: "Toggle Appearance",
            subtitle: "Switch between Light and Dark Mode",
            systemAction: .toggleAppearance,
            sfSymbol: "circle.lefthalf.filled",
            keywords: ["toggle dark mode", "toggle light mode", "switch theme", "appearance"]
        ))

        // Verified System Settings panes (bundle IDs verified on macOS 27.2.1)
        let panes: [(title: String, bundleID: String, symbol: String, keywords: [String])] = [
            ("Appearance", "com.apple.Appearance-Settings.extension", "paintbrush.fill",
             ["light mode", "dark mode", "theme", "accent color", "highlight color", "scroll bars", "sidebar icon size"]),
            ("Displays", "com.apple.Displays-Settings.extension", "display",
             ["monitor", "screen", "resolution", "brightness", "night shift", "true tone", "refresh rate", "promotion", "hdr", "arrangement", "color profile"]),
            ("Wi-Fi", "com.apple.wifi-settings-extension", "wifi",
             ["wifi", "wireless", "internet", "ssid", "hotspot"]),
            ("Bluetooth", "com.apple.BluetoothSettings", "dot.radiowaves.left.and.right",
             ["airpods", "headphones", "pair", "devices", "wireless"]),
            ("Network", "com.apple.Network-Settings.extension", "network",
             ["ethernet", "dns", "proxy", "firewall", "ip address", "internet"]),
            ("VPN", "com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension", "lock.shield",
             ["vpn", "tailscale", "wireguard", "tunnel"]),
            ("Sound", "com.apple.Sound-Settings.extension", "speaker.wave.3.fill",
             ["audio", "volume", "output", "input", "microphone", "mic", "speakers", "headphones", "alert"]),
            ("Keyboard", "com.apple.Keyboard-Settings.extension", "keyboard",
             ["shortcuts", "keybindings", "key repeat", "modifier keys", "caps lock", "input sources", "dictation", "text replacement"]),
            ("Trackpad", "com.apple.Trackpad-Settings.extension", "rectangle.and.hand.point.up.left.filled",
             ["gestures", "tap to click", "natural scrolling", "scroll", "tracking speed"]),
            ("Mouse", "com.apple.Mouse-Settings.extension", "computermouse.fill",
             ["pointer", "cursor", "scroll", "tracking speed"]),
            ("Battery", "com.apple.Battery-Settings.extension", "battery.75percent",
             ["power", "low power mode", "energy", "charging", "battery health"]),
            ("Desktop & Dock", "com.apple.Desktop-Settings.extension", "dock.rectangle",
             ["dock", "mission control", "hot corners", "stage manager", "spaces", "autohide", "windows", "tiling"]),
            ("Wallpaper", "com.apple.NeptuneOneExtension", "photo.fill",
             ["background", "desktop picture", "screen saver"]),
            ("Control Center", "com.apple.ControlCenter-Settings.extension", "switch.2",
             ["menu bar", "clock", "spotlight icon", "siri icon"]),
            ("Spotlight", "com.apple.Spotlight-Settings.extension", "magnifyingglass",
             ["search privacy", "indexing", "search results"]),
            ("Notifications", "com.apple.Notifications-Settings.extension", "bell.badge.fill",
             ["alerts", "banners", "badges"]),
            ("Focus", "com.apple.Focus-Settings.extension", "moon.stars.fill",
             ["do not disturb", "dnd", "work mode"]),
            ("Screen Time", "com.apple.Screen-Time-Settings.extension", "hourglass",
             ["usage", "limits", "downtime"]),
            ("General", "com.apple.systempreferences.GeneralSettings", "gear",
             ["about", "system info", "macOS version"]),
            ("Software Update", "com.apple.Software-Update-Settings.extension", "arrow.triangle.2.circlepath",
             ["macos update", "upgrade", "system update"]),
            ("Storage", "com.apple.settings.Storage", "internaldrive.fill",
             ["disk space", "free space", "system data", "ssd"]),
            ("AirDrop & Handoff", "com.apple.AirDrop-Handoff-Settings.extension", "airplayaudio",
             ["airdrop", "handoff", "universal clipboard", "continuity"]),
            ("Login Items & Extensions", "com.apple.LoginItems-Settings.extension", "power.circle",
             ["startup apps", "launch at login", "background items", "extensions"]),
            ("Date & Time", "com.apple.Date-Time-Settings.extension", "clock.fill",
             ["timezone", "clock", "24-hour"]),
            ("Language & Region", "com.apple.systempreferences.InternationalSettingsExtension", "globe",
             ["locale", "currency", "temperature", "calendar"]),
            ("Sharing", "com.apple.Sharing-Settings.extension", "folder.badge.person.crop",
             ["ssh", "remote login", "screen sharing", "file sharing", "hostname"]),
            ("Time Machine", "com.apple.Time-Machine-Settings.extension", "clock.arrow.circlepath",
             ["backup", "snapshots"]),
            ("Startup Disk", "com.apple.Startup-Disk-Settings.extension", "externaldrive.fill",
             ["boot disk", "volume"]),
            ("Transfer or Reset", "com.apple.Transfer-Reset-Settings.extension", "arrow.counterclockwise",
             ["erase", "factory reset", "migration"]),
            ("Privacy & Security", "com.apple.settings.PrivacySecurity.extension", "hand.raised.fill",
             ["permissions", "accessibility", "full disk access", "screen recording", "camera", "microphone", "automation", "filevault", "gatekeeper"]),
            ("Lock Screen", "com.apple.Lock-Screen-Settings.extension", "lock.fill",
             ["screen saver", "sleep", "display off", "password delay"]),
            ("Touch ID & Password", "com.apple.Touch-ID-Settings.extension", "touchid",
             ["fingerprint", "password", "apple watch unlock"]),
            ("Users & Groups", "com.apple.Users-Groups-Settings.extension", "person.2.fill",
             ["accounts", "admin", "guest"]),
            ("Accessibility", "com.apple.Accessibility-Settings.extension", "accessibility",
             ["zoom", "voiceover", "reduce motion", "reduce transparency", "cursor size"]),
            ("Apple Account", "com.apple.systempreferences.AppleIDSettings", "person.crop.circle",
             ["icloud", "apple id", "find my"]),
            ("Internet Accounts", "com.apple.Internet-Accounts-Settings.extension", "at",
             ["mail accounts", "google", "calendar", "contacts"]),
            ("Printers & Scanners", "com.apple.Print-Scan-Settings.extension", "printer.fill",
             ["print", "scanner"]),
            ("Apple Intelligence & Siri", "com.apple.Siri-Settings.extension", "sparkles",
             ["siri", "apple intelligence", "voice"]),
            ("Wallet & Apple Pay", "com.apple.WalletSettingsExtension", "creditcard.fill",
             ["apple pay", "cards"]),
        ]

        for pane in panes {
            items.append(SearchItem(
                id: "settings:\(pane.bundleID)",
                kind: .settingsPane,
                title: pane.title,
                subtitle: "System Settings",
                settingsURL: "x-apple.systempreferences:\(pane.bundleID)",
                sfSymbol: pane.symbol,
                keywords: pane.keywords
            ))
        }

        return items
    }
}
