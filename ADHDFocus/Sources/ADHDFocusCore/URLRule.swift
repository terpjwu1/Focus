import Foundation

public struct URLRule {
    public let rawValue: String
    public let host: String
    public let pathPattern: String

    public init?(_ rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return nil }

        var remainder = trimmed
        if let schemeRange = remainder.range(of: "://") {
            remainder.removeSubrange(remainder.startIndex..<schemeRange.upperBound)
        }

        let parts = remainder.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        let host = String(parts.first ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard host.contains(".") else { return nil }

        self.rawValue = rawValue
        self.host = host.replacingOccurrences(of: "*.", with: "")
        self.pathPattern = parts.count > 1 ? "/" + String(parts[1]) : "/*"
    }

    public func matches(_ url: URL) -> Bool {
        guard let urlHost = url.host?.lowercased() else { return false }
        let hostMatches = urlHost == host || urlHost.hasSuffix(".\(host)")
        guard hostMatches else { return false }

        let path = url.path.isEmpty ? "/" : url.path
        return wildcard(pattern: pathPattern, matches: path)
    }

    private func wildcard(pattern: String, matches value: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: pattern)
            .replacingOccurrences(of: "\\*", with: ".*")
        return value.range(of: "^\(escaped)$", options: [.regularExpression, .caseInsensitive]) != nil
    }
}
