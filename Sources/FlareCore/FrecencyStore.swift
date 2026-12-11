import Foundation

public struct FrecencyEntry: Codable, Equatable, Sendable {
    public var score: Double
    public var lastAccessed: TimeInterval

    public init(score: Double, lastAccessed: TimeInterval) {
        self.score = score
        self.lastAccessed = lastAccessed
    }
}

/// Time-decayed frecency store using zoxide's decay buckets,
/// plus optional filtered, log-scaled zoxide scores.
public final class FrecencyStore: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String: FrecencyEntry] = [:]
    private var zoxideScores: [String: Double] = [:]
    private let storageURL: URL?

    public init(storageURL: URL? = FlareConfig.stateDirectoryURL.appendingPathComponent("frecency.json")) {
        self.storageURL = storageURL
        load()
    }

    public func recordVisit(itemID: String, now: Date = Date()) {
        lock.lock()
        let timestamp = now.timeIntervalSince1970
        if var existing = entries[itemID] {
            existing.score += 1.0
            existing.lastAccessed = timestamp
            entries[itemID] = existing
        } else {
            entries[itemID] = FrecencyEntry(score: 1.0, lastAccessed: timestamp)
        }
        let snapshot = entries
        lock.unlock()

        saveAsync(snapshot)
    }

    /// Computes zoxide-style time-decayed frecency for a Flare item.
    public func frecency(for itemID: String, now: Date = Date()) -> Double {
        lock.lock()
        let entry = entries[itemID]
        lock.unlock()

        guard let entry else { return 0.0 }
        let age = max(0.0, now.timeIntervalSince1970 - entry.lastAccessed)
        let multiplier: Double
        if age < 3_600 {
            multiplier = 4.0
        } else if age < 86_400 {
            multiplier = 2.0
        } else if age < 604_800 {
            multiplier = 0.5
        } else {
            multiplier = 0.25
        }
        return entry.score * multiplier
    }

    /// Log-scaled, capped boost from zoxide so CLI habits help cold-start dev dirs
    /// without overpowering exact matches or direct GUI frecency.
    public func zoxideBoost(forPath path: String) -> Double {
        lock.lock()
        let raw = zoxideScores[path] ?? 0.0
        lock.unlock()
        guard raw > 0 else { return 0.0 }
        return min(35.0, log2(1.0 + raw) * 4.5)
    }

    public func zoxidePaths() -> [String] {
        lock.lock()
        let paths = Array(zoxideScores.keys)
        lock.unlock()
        return paths
    }

    public func updateZoxideScores(_ scores: [String: Double]) {
        lock.lock()
        zoxideScores = scores
        lock.unlock()
    }

    /// Parses output of `zoxide query --list --score`, filtering ignored paths.
    public static func parseZoxideOutput(
        _ output: String,
        ignoreNames: Set<String>,
        ignorePaths: [String]
    ) -> [String: Double] {
        var result: [String: Double] = [:]
        for line in output.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            guard let spaceIdx = trimmed.firstIndex(where: { $0 == " " || $0 == "\t" }) else { continue }
            let scoreStr = String(trimmed[..<spaceIdx])
            let pathPart = String(trimmed[spaceIdx...]).trimmingCharacters(in: .whitespaces)
            guard let score = Double(scoreStr), !pathPart.isEmpty else { continue }
            let cleanPath = pathPart == "/" ? "/" : (pathPart.hasSuffix("/") ? String(pathPart.dropLast()) : pathPart)
            if shouldIgnore(path: cleanPath, ignoreNames: ignoreNames, ignorePaths: ignorePaths) {
                continue
            }
            result[cleanPath] = score
        }
        return result
    }

    public static func shouldIgnore(path: String, ignoreNames: Set<String>, ignorePaths: [String]) -> Bool {
        for prefix in ignorePaths {
            if path == prefix || path.hasPrefix(prefix + "/") {
                return true
            }
        }
        for component in path.split(separator: "/") {
            if ignoreNames.contains(String(component)) {
                return true
            }
        }
        return false
    }

    private func load() {
        guard let url = storageURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: FrecencyEntry].self, from: data)
        else { return }
        lock.lock()
        entries = decoded
        lock.unlock()
    }

    private func saveAsync(_ snapshot: [String: FrecencyEntry]) {
        guard let url = storageURL else { return }
        DispatchQueue.global(qos: .utility).async {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(snapshot)
                try data.write(to: url, options: .atomic)
            } catch {
                // Non-fatal: frecency will be persisted on next selection.
            }
        }
    }
}
