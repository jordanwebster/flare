import AppKit
import FlareCore
import Foundation

@MainActor
public final class IndexController {
    public private(set) var config: FlareConfig
    public private(set) var items: [SearchItem] = []
    public private(set) var apps: [SearchItem] = []
    public let frecency = FrecencyStore()

    public var onConfigReloaded: ((FlareConfig) -> Void)?
    public var onIndexUpdated: (() -> Void)?

    private var configWatcher: DispatchSourceFileSystemObject?
    private var zoxideWatcher: DispatchSourceFileSystemObject?
    private var periodicTimer: Timer?

    private let settingsItems: [SearchItem] = SettingsCatalog.allItems()

    public init() {
        FlareConfig.ensureDefaultExists()
        self.config = FlareConfig.load()
        watchConfigDirectory()
        watchZoxideDirectory()
        startPeriodicRefresh()
    }

    public func reloadAll() {
        config = FlareConfig.load()
        onConfigReloaded?(config)
        refreshIndexAsync()
    }

    public func refreshIndexAsync() {
        let currentConfig = config
        let frecencyStore = frecency
        let settings = settingsItems

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var zoxidePaths: [String] = []
            if currentConfig.zoxideBoost {
                let zScores = Self.queryZoxide(config: currentConfig)
                frecencyStore.updateZoxideScores(zScores)
                zoxidePaths = Array(zScores.keys)
            }

            let scannedApps = DirectoryScanner.scanApplications()
            let scannedDirs = DirectoryScanner.scanDirectories(
                config: currentConfig,
                zoxidePaths: zoxidePaths
            )

            var combined: [SearchItem] = []
            combined.reserveCapacity(scannedApps.count + scannedDirs.count + settings.count)
            combined.append(contentsOf: scannedApps)
            combined.append(contentsOf: scannedDirs)
            combined.append(contentsOf: settings)

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.apps = scannedApps
                self.items = combined
                self.onIndexUpdated?()
            }
        }
    }

    private func startPeriodicRefresh() {
        // Refresh app/folder index every 3 minutes in background so new repos/worktrees/apps appear automatically.
        periodicTimer = Timer.scheduledTimer(withTimeInterval: 180, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshIndexAsync()
            }
        }
    }

    private func watchConfigDirectory() {
        let dirPath = FlareConfig.configDirectoryURL.path
        try? FileManager.default.createDirectory(atPath: dirPath, withIntermediateDirectories: true)
        let fd = open(dirPath, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.reloadAll()
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        configWatcher = source
    }

    private func watchZoxideDirectory() {
        let zDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/zoxide").path
        guard FileManager.default.fileExists(atPath: zDir) else { return }
        let fd = open(zDir, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.refreshIndexAsync()
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        zoxideWatcher = source
    }

    private nonisolated static func queryZoxide(config: FlareConfig) -> [String: Double] {
        let candidates = ["/opt/homebrew/bin/zoxide", "/usr/local/bin/zoxide"]
        guard let bin = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            return [:]
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: bin)
        process.arguments = ["query", "--list", "--score"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let text = String(data: data, encoding: .utf8) else {
                return [:]
            }
            return FrecencyStore.parseZoxideOutput(
                text,
                ignoreNames: config.ignoreNames,
                ignorePaths: config.ignorePaths
            )
        } catch {
            return [:]
        }
    }
}
