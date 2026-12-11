import AppKit
import Darwin
import FlareCore
import Foundation

private struct FileFingerprint: Equatable {
    let mtimeSec: Int
    let mtimeNsec: Int
    let size: Int64
    let inode: UInt64

    static func of(path: String) -> FileFingerprint? {
        var st = stat()
        guard stat(path, &st) == 0 else { return nil }
        return FileFingerprint(
            mtimeSec: st.st_mtimespec.tv_sec,
            mtimeNsec: st.st_mtimespec.tv_nsec,
            size: st.st_size,
            inode: st.st_ino
        )
    }
}

@MainActor
public final class IndexController {
    public private(set) var config: FlareConfig
    public private(set) var items: [SearchItem] = []
    public private(set) var apps: [SearchItem] = []
    public let frecency = FrecencyStore()

    public var onConfigReloaded: ((FlareConfig) -> Void)?
    public var onIndexUpdated: (() -> Void)?

    // Single serial queue guarantees AT MOST ONE background scan ever runs at a time.
    private let scanQueue = DispatchQueue(label: "dev.jlw.flare.index", qos: .utility)
    private var isScanning = false
    private var pendingRescan = false
    private var debounceWork: DispatchWorkItem?
    private var configDebounceWork: DispatchWorkItem?

    private var configWatcher: DispatchSourceFileSystemObject?
    private var lastConfigFingerprint: FileFingerprint?
    private var periodicTimer: Timer?

    private let settingsItems: [SearchItem] = SettingsCatalog.allItems()

    public init() {
        FlareConfig.ensureDefaultExists()
        self.config = FlareConfig.load()
        self.lastConfigFingerprint = FileFingerprint.of(path: FlareConfig.configFileURL.path)
        watchConfigDirectory()
        startPeriodicRefresh()
    }

    public func reloadAll() {
        config = FlareConfig.load()
        lastConfigFingerprint = FileFingerprint.of(path: FlareConfig.configFileURL.path)
        onConfigReloaded?(config)
        refreshIndexAsync()
    }

    /// Coalesced single-flight async refresh: never spawns concurrent scans.
    public func refreshIndexAsync() {
        if isScanning {
            pendingRescan = true
            return
        }
        isScanning = true
        pendingRescan = false

        let currentConfig = config
        let frecencyStore = frecency
        let settings = settingsItems

        scanQueue.async { [weak self] in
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
                self.isScanning = false
                self.onIndexUpdated?()

                if self.pendingRescan {
                    self.pendingRescan = false
                    self.scheduleDebouncedRefresh(delay: 1.5)
                }
            }
        }
    }

    private func scheduleDebouncedRefresh(delay: TimeInterval) {
        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.refreshIndexAsync()
        }
        debounceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func startPeriodicRefresh() {
        // Refresh app/folder index every 5 minutes in background so new repos/worktrees/apps appear automatically.
        periodicTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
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
            eventMask: [.write, .rename],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            guard let self else { return }
            self.configDebounceWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let fp = FileFingerprint.of(path: FlareConfig.configFileURL.path)
                guard fp != self.lastConfigFingerprint else { return }
                self.lastConfigFingerprint = fp
                self.reloadAll()
            }
            self.configDebounceWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        configWatcher = source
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
