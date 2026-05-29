import Foundation

public struct FocusConfig: Codable, Equatable, Sendable {
    public var hardBlockedDomains: [String]
    public var smartBlockedURLs: [String]
    public var blockedAppBundleIDs: [String]
    public var browserPollIntervalSeconds: TimeInterval

    public init(
        hardBlockedDomains: [String],
        smartBlockedURLs: [String],
        blockedAppBundleIDs: [String],
        browserPollIntervalSeconds: TimeInterval
    ) {
        self.hardBlockedDomains = hardBlockedDomains
        self.smartBlockedURLs = smartBlockedURLs
        self.blockedAppBundleIDs = blockedAppBundleIDs
        self.browserPollIntervalSeconds = browserPollIntervalSeconds
    }

    public static let `default` = FocusConfig(
        hardBlockedDomains: [
            "youtube.com",
            "reddit.com",
            "x.com",
            "twitter.com",
            "instagram.com",
            "tiktok.com",
            "facebook.com"
        ],
        smartBlockedURLs: [
            "youtube.com/shorts/*",
            "reddit.com/r/all/*",
            "reddit.com/r/popular/*"
        ],
        blockedAppBundleIDs: [],
        browserPollIntervalSeconds: 1
    )
}

public final class ConfigStore {
    public let directoryURL: URL
    public let configURL: URL

    public init(fileManager: FileManager = .default) {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        directoryURL = base.appendingPathComponent("ADHD Focus", isDirectory: true)
        configURL = directoryURL.appendingPathComponent("config.json")
    }

    public func load() -> FocusConfig {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            guard FileManager.default.fileExists(atPath: configURL.path) else {
                try save(.default)
                return .default
            }

            let data = try Data(contentsOf: configURL)
            return try JSONDecoder().decode(FocusConfig.self, from: data)
        } catch {
            NSLog("ADHD Focus config load failed: \(error)")
            return .default
        }
    }

    public func save(_ config: FocusConfig) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: configURL, options: .atomic)
    }
}
