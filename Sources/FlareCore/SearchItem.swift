import Foundation

public enum SearchItemKind: String, Codable, Sendable, Equatable {
    case app
    case directory
    case settingsPane
    case action
}

public enum SystemActionKind: String, Codable, Sendable, Equatable {
    case setLightMode
    case setDarkMode
    case toggleAppearance
}

public struct SearchItem: Equatable, Hashable, Sendable {
    public let id: String
    public let kind: SearchItemKind
    public let title: String
    public let subtitle: String
    public let path: String?
    public let bundleIdentifier: String?
    public let settingsURL: String?
    public let systemAction: SystemActionKind?
    public let sfSymbol: String?
    public let keywords: [String]
    public let isPinned: Bool

    /// Precomputed lowercased fields for zero-allocation hot-path matching.
    public let titleLower: String
    public let pathLower: String
    public let keywordsLower: [String]

    public init(
        id: String,
        kind: SearchItemKind,
        title: String,
        subtitle: String,
        path: String? = nil,
        bundleIdentifier: String? = nil,
        settingsURL: String? = nil,
        systemAction: SystemActionKind? = nil,
        sfSymbol: String? = nil,
        keywords: [String] = [],
        isPinned: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.path = path
        self.bundleIdentifier = bundleIdentifier
        self.settingsURL = settingsURL
        self.systemAction = systemAction
        self.sfSymbol = sfSymbol
        self.keywords = keywords
        self.isPinned = isPinned
        self.titleLower = title.lowercased()
        self.pathLower = (path ?? "").lowercased()
        self.keywordsLower = keywords.map { $0.lowercased() }
    }

    public static func == (lhs: SearchItem, rhs: SearchItem) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

public struct SearchResult: Equatable, Sendable {
    public let item: SearchItem
    public let score: Double
    /// Character indices in `item.title` that matched the query (for visual highlighting).
    public let matchedTitleIndices: [Int]
    public let isRunning: Bool
    public let badgeText: String?

    public init(
        item: SearchItem,
        score: Double,
        matchedTitleIndices: [Int] = [],
        isRunning: Bool = false,
        badgeText: String? = nil
    ) {
        self.item = item
        self.score = score
        self.matchedTitleIndices = matchedTitleIndices
        self.isRunning = isRunning
        self.badgeText = badgeText
    }
}

public enum PathFormatting {
    public static func abbreviateHome(_ path: String, home: String = FileManager.default.homeDirectoryForCurrentUser.path) -> String {
        if path == home { return "~" }
        if path.hasPrefix(home + "/") {
            return "~" + String(path.dropFirst(home.count))
        }
        return path
    }
}
