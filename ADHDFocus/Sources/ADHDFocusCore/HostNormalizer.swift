import Foundation

public enum HostNormalizer {
    public static func domains(from rawRules: [String]) -> [String] {
        let domains = rawRules
            .flatMap { domainVariants(for: $0) }
            .filter { !$0.isEmpty }

        return Array(Set(domains)).sorted()
    }

    private static func domainVariants(for rawRule: String) -> [String] {
        var value = rawRule.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty, !value.hasPrefix("#") else { return [] }

        if let schemeRange = value.range(of: "://") {
            value.removeSubrange(value.startIndex..<schemeRange.upperBound)
        }

        value = String(value.split(separator: "/").first ?? "")
        value = String(value.split(separator: ":").first ?? "")
        value = value.replacingOccurrences(of: "*.", with: "")
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "."))

        guard value.contains(".") else { return [] }

        if value.hasPrefix("www.") {
            return [String(value.dropFirst(4)), value]
        }

        return [value, "www.\(value)"]
    }
}
