import AppKit
import FlareCore
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let indexController = IndexController()
    private let executor = ActionExecutor()
    private let hotkeyManager = HotkeyManager()

    private var panel: LauncherPanel!
    private var viewController: LauncherViewController!
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        viewController = LauncherViewController(indexController: indexController, executor: executor)
        viewController.onDismiss = { [weak self] in
            self?.hideLauncher()
        }

        panel = LauncherPanel(contentRect: NSRect(x: 0, y: 0, width: Theme.panelWidth, height: 420))
        panel.contentViewController = viewController
        panel.onResignKey = { [weak self] in
            self?.hideLauncher()
        }

        hotkeyManager.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggleLauncher:
                self.toggleLauncher()
            case .toggleApp(let app, let toggle):
                if self.panel.isVisible {
                    self.hideLauncher()
                }
                self.executor.toggleApp(named: app, toggle: toggle, indexedApps: self.indexController.apps)
            }
        }

        indexController.onConfigReloaded = { [weak self] config in
            guard let self else { return }
            self.hotkeyManager.reload(config: config)
            self.configureMenuBar(show: config.showMenuBarIcon)
        }

        indexController.onIndexUpdated = { [weak self] in
            self?.viewController.refreshResultsIfVisible()
        }

        // Initial load: register hotkeys, build menu bar, kick off async index scan.
        hotkeyManager.reload(config: indexController.config)
        configureMenuBar(show: indexController.config.showMenuBarIcon)
        indexController.refreshIndexAsync()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager.shutdown()
    }

    func toggleLauncher() {
        if panel.isVisible {
            hideLauncher()
        } else {
            showLauncher()
        }
    }

    func showLauncher() {
        viewController.prepareForShow()
        panel.positionOnActiveScreen(height: viewController.preferredPanelHeight())
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func hideLauncher() {
        panel.orderOut(nil)
    }

    private func configureMenuBar(show: Bool) {
        if !show {
            if let existing = statusItem {
                NSStatusBar.system.removeStatusItem(existing)
                statusItem = nil
            }
            return
        }

        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            if let button = item.button {
                button.image = FlareMark.templateImage(size: 17)
                button.image?.accessibilityDescription = "Flare"
            }
            statusItem = item
        }

        let menu = NSMenu()

        let openItem = NSMenuItem(title: "Open Flare (\(indexController.config.launcherHotkey))", action: #selector(openFromMenu), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        if let err = hotkeyManager.launcherHotkeyError {
            menu.addItem(.separator())
            let warn = NSMenuItem(title: "⚠ \(err)", action: #selector(openKeyboardSettings), keyEquivalent: "")
            warn.target = self
            menu.addItem(warn)
        }

        menu.addItem(.separator())

        let reloadItem = NSMenuItem(title: "Reload Index & Config", action: #selector(reloadFromMenu), keyEquivalent: "r")
        reloadItem.target = self
        menu.addItem(reloadItem)

        let editConfig = NSMenuItem(title: "Edit config.toml", action: #selector(editConfigFromMenu), keyEquivalent: ",")
        editConfig.target = self
        menu.addItem(editConfig)

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Flare", action: #selector(quitFromMenu), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    @objc private func openFromMenu() {
        showLauncher()
    }

    @objc private func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func reloadFromMenu() {
        indexController.reloadAll()
    }

    @objc private func editConfigFromMenu() {
        FlareConfig.ensureDefaultExists()
        NSWorkspace.shared.open(FlareConfig.configFileURL)
    }

    /// Runs each time the menu opens, since the login item can also be changed in System Settings.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleLaunchAtLogin) {
            menuItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        }
        return true
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            NSLog("Could not change the login item: \(error.localizedDescription)")
        }
        // Turned off in System Settings, it can only be turned back on there.
        if service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    @objc private func quitFromMenu() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
