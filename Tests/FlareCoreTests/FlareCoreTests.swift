import FlareCore
import Foundation
import XCTest

final class FlareCoreTests: XCTestCase {
    private let home = "/Users/tester"

    private func sampleItems() -> [SearchItem] {
        var items: [SearchItem] = []

        // Apps
        items.append(SearchItem(
            id: "app:/Applications/Amux.app",
            kind: .app,
            title: "Amux",
            subtitle: "/Applications/Amux.app",
            path: "/Applications/Amux.app",
            bundleIdentifier: "sh.amux.desktop"
        ))
        items.append(SearchItem(
            id: "app:/Applications/Ghostty.app",
            kind: .app,
            title: "Ghostty",
            subtitle: "/Applications/Ghostty.app",
            path: "/Applications/Ghostty.app",
            bundleIdentifier: "com.mitchellh.ghostty"
        ))
        items.append(SearchItem(
            id: "app:/Applications/Google Chrome.app",
            kind: .app,
            title: "Google Chrome",
            subtitle: "/Applications/Google Chrome.app",
            path: "/Applications/Google Chrome.app",
            bundleIdentifier: "com.google.Chrome"
        ))

        // Core pinned folders
        items.append(SearchItem(
            id: "dir:\(home)/Documents",
            kind: .directory,
            title: "Documents",
            subtitle: "~/Documents",
            path: "\(home)/Documents",
            isPinned: true
        ))
        items.append(SearchItem(
            id: "dir:/Applications",
            kind: .directory,
            title: "Applications",
            subtitle: "/Applications",
            path: "/Applications",
            keywords: ["apps", "applications folder"],
            isPinned: true
        ))
        items.append(SearchItem(
            id: "dir:\(home)/Applications",
            kind: .directory,
            title: "Applications",
            subtitle: "~/Applications",
            path: "\(home)/Applications",
            isPinned: false
        ))
        items.append(SearchItem(
            id: "dir:\(home)/Downloads",
            kind: .directory,
            title: "Downloads",
            subtitle: "~/Downloads",
            path: "\(home)/Downloads",
            isPinned: true
        ))

        // Nested dev directories
        items.append(SearchItem(
            id: "dir:\(home)/source/amux",
            kind: .directory,
            title: "amux",
            subtitle: "~/source/amux",
            path: "\(home)/source/amux"
        ))
        items.append(SearchItem(
            id: "dir:\(home)/source/amux_backup",
            kind: .directory,
            title: "amux_backup",
            subtitle: "~/source/amux_backup",
            path: "\(home)/source/amux_backup"
        ))
        items.append(SearchItem(
            id: "dir:\(home)/source/amux/notes",
            kind: .directory,
            title: "notes",
            subtitle: "~/source/amux/notes",
            path: "\(home)/source/amux/notes"
        ))
        items.append(SearchItem(
            id: "dir:\(home)/source/amux/crates",
            kind: .directory,
            title: "crates",
            subtitle: "~/source/amux/crates",
            path: "\(home)/source/amux/crates"
        ))
        items.append(SearchItem(
            id: "dir:\(home)/source/foo/documents",
            kind: .directory,
            title: "documents",
            subtitle: "~/source/foo/documents",
            path: "\(home)/source/foo/documents"
        ))

        // Settings & Appearance Actions
        items.append(contentsOf: SettingsCatalog.allItems())
        return items
    }

    func testDocumentsRanksDocumentsFolderFirst() {
        let store = FrecencyStore(storageURL: nil)
        let ctx = SearchContext(home: home)
        let results = SearchEngine.search(query: "documents", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertFalse(results.isEmpty)
        XCTAssertEqual(results[0].item.path, "\(home)/Documents")
    }

    func testApplicationsRanksRootApplicationsFolderFirst() {
        let store = FrecencyStore(storageURL: nil)
        let ctx = SearchContext(home: home)
        let results = SearchEngine.search(query: "applications", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertFalse(results.isEmpty)
        XCTAssertEqual(results[0].item.path, "/Applications")
    }

    func testShortPrefixAppRanksApplicationsAboveUnvisitedNestedAppDirs() {
        var items = sampleItems()
        items.append(SearchItem(
            id: "dir:\(home)/source/herdr/src/app",
            kind: .directory,
            title: "app",
            subtitle: "~/source/herdr/src/app",
            path: "\(home)/source/herdr/src/app"
        ))
        items.append(SearchItem(
            id: "dir:\(home)/source/opencode/packages/app",
            kind: .directory,
            title: "app",
            subtitle: "~/source/opencode/packages/app",
            path: "\(home)/source/opencode/packages/app"
        ))

        let store = FrecencyStore(storageURL: nil)
        let ctx = SearchContext(home: home)
        let results = SearchEngine.search(query: "App", items: items, frecency: store, context: ctx)
        XCTAssertFalse(results.isEmpty)
        XCTAssertEqual(results[0].item.path, "/Applications")

        // Multi-token still jumps straight to the nested folder when targeted.
        let nested = SearchEngine.search(query: "herdr app", items: items, frecency: store, context: ctx)
        XCTAssertEqual(nested.first?.item.path, "\(home)/source/herdr/src/app")
    }

    func testLightModeShowsActionFirstAndAppearanceSecond() {
        let store = FrecencyStore(storageURL: nil)
        let ctx = SearchContext(isDarkMode: true, home: home)
        let results = SearchEngine.search(query: "light mode", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertGreaterThanOrEqual(results.count, 2)
        XCTAssertEqual(results[0].item.id, "action:light-mode")
        XCTAssertEqual(results[1].item.id, "settings:com.apple.Appearance-Settings.extension")
    }

    func testDarkModeShowsActiveBadgeWhenDarkModeIsActive() {
        let store = FrecencyStore(storageURL: nil)
        let ctx = SearchContext(isDarkMode: true, home: home)
        let results = SearchEngine.search(query: "dark mode", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertGreaterThanOrEqual(results.count, 2)
        XCTAssertEqual(results[0].item.id, "action:dark-mode")
        XCTAssertEqual(results[0].badgeText, "Active")
        XCTAssertEqual(results[1].item.id, "settings:com.apple.Appearance-Settings.extension")
    }

    func testAppearanceRanksSettingsPaneFirst() {
        let store = FrecencyStore(storageURL: nil)
        let ctx = SearchContext(home: home)
        let results = SearchEngine.search(query: "appearance", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertFalse(results.isEmpty)
        XCTAssertEqual(results[0].item.id, "settings:com.apple.Appearance-Settings.extension")
    }

    func testDisplaysAndNightShiftFindDisplaysPane() {
        let store = FrecencyStore(storageURL: nil)
        let ctx = SearchContext(home: home)

        let r1 = SearchEngine.search(query: "displays", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertEqual(r1.first?.item.id, "settings:com.apple.Displays-Settings.extension")

        let r2 = SearchEngine.search(query: "night shift", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertEqual(r2.first?.item.id, "settings:com.apple.Displays-Settings.extension")
    }

    func testMultiTokenZoxideStylePathMatching() {
        let store = FrecencyStore(storageURL: nil)
        let ctx = SearchContext(home: home)

        let r1 = SearchEngine.search(query: "amux notes", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertEqual(r1.first?.item.path, "\(home)/source/amux/notes")

        let r2 = SearchEngine.search(query: "amux cr", items: sampleItems(), frecency: store, context: ctx)
        XCTAssertEqual(r2.first?.item.path, "\(home)/source/amux/crates")
    }

    func testZoxideFilteringAndLogScaledBoost() {
        let raw = """
         150.0 \(home)/source/amux
           0.2 \(home)/.gemini/antigravity-cli/brain/4356c0ef
           2.0 \(home)/source/amux/buck-out/v2
        """
        let config = FlareConfig.default(home: home)
        let parsed = FrecencyStore.parseZoxideOutput(
            raw,
            ignoreNames: config.ignoreNames,
            ignorePaths: config.ignorePaths
        )
        XCTAssertEqual(parsed["\(home)/source/amux"], 150.0)
        XCTAssertNil(parsed["\(home)/.gemini/antigravity-cli/brain/4356c0ef"])
        XCTAssertNil(parsed["\(home)/source/amux/buck-out/v2"])

        let store = FrecencyStore(storageURL: nil)
        store.updateZoxideScores(parsed)
        let boost = store.zoxideBoost(forPath: "\(home)/source/amux")
        XCTAssertGreaterThan(boost, 20.0)
        XCTAssertLessThanOrEqual(boost, 35.0)
    }

    func testConfigParsing() {
        let toml = """
        launcher_hotkey = "opt+space"
        terminal = "Ghostty"
        zoxide_boost = false

        [folders]
        pinned = ["~/Documents", "/Applications"]
        roots = ["~/source:4", "~/.wt/trees"]
        ignore = ["target", "buck-out"]

        [hotkeys]
        "hyper+a" = "Amux"
        "hyper+s" = { app = "Ghostty", toggle = false }
        # "hyper+d" = "Xcode"
        "hyper+f" = "Google Chrome"
        """
        let cfg = FlareConfig.parse(toml: toml, home: home)
        XCTAssertEqual(cfg.launcherHotkey, "opt+space")
        XCTAssertEqual(cfg.zoxideBoost, false)
        XCTAssertEqual(cfg.pinnedFolders, ["\(home)/Documents", "/Applications"])
        XCTAssertEqual(cfg.folderRoots, [
            FolderRoot(path: "\(home)/source", maxDepth: 4),
            FolderRoot(path: "\(home)/.wt/trees", maxDepth: 3),
        ])
        XCTAssertEqual(cfg.ignoreNames, ["target", "buck-out"])
        XCTAssertEqual(cfg.appHotkeys, [
            AppHotkey(shortcut: "hyper+a", app: "Amux", toggle: true),
            AppHotkey(shortcut: "hyper+s", app: "Ghostty", toggle: false),
            AppHotkey(shortcut: "hyper+f", app: "Google Chrome", toggle: true),
        ])
    }
}
