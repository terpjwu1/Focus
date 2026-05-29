import ADHDFocusCore
import Foundation

struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() {
        throw TestFailure(description: message)
    }
}

func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) throws {
    if actual != expected {
        throw TestFailure(description: "\(message)\nExpected: \(expected)\nActual: \(actual)")
    }
}

func require<T>(_ value: T?, _ message: String) throws -> T {
    guard let value else {
        throw TestFailure(description: message)
    }
    return value
}

func testHardBlockDomainsAreNormalizedAndExpandedForWWW() throws {
    let domains = HostNormalizer.domains(from: [
        " https://YouTube.com/shorts/ ",
        "*.reddit.com",
        "www.instagram.com",
        "# ignored",
        "localhost",
        ""
    ])

    try expectEqual(domains, [
        "instagram.com",
        "reddit.com",
        "www.instagram.com",
        "www.reddit.com",
        "www.youtube.com",
        "youtube.com"
    ], "hard block domains should normalize, dedupe, and include www aliases")
}

func testHostNormalizerDeduplicatesVariants() throws {
    let domains = HostNormalizer.domains(from: [
        "youtube.com",
        "https://youtube.com/watch",
        "www.youtube.com"
    ])

    try expectEqual(domains, [
        "www.youtube.com",
        "youtube.com"
    ], "host normalizer should dedupe repeated variants")
}

func testPathRuleMatchesHostAndWildcardPath() throws {
    let rule = try require(URLRule("youtube.com/shorts/*"), "rule should parse")
    let exactHost = try require(URL(string: "https://youtube.com/shorts/abc"), "url should parse")
    let wwwHost = try require(URL(string: "https://www.youtube.com/shorts/abc"), "url should parse")
    let differentPath = try require(URL(string: "https://youtube.com/watch?v=abc"), "url should parse")
    let differentHost = try require(URL(string: "https://vimeo.com/shorts/abc"), "url should parse")

    try expect(rule.matches(exactHost), "rule should match exact host")
    try expect(rule.matches(wwwHost), "rule should match www subdomain")
    try expect(!rule.matches(differentPath), "rule should not match a different path")
    try expect(!rule.matches(differentHost), "rule should not match a different host")
}

func testPathRuleWithoutPathMatchesWholeHost() throws {
    let rule = try require(URLRule("reddit.com"), "rule should parse")
    let root = try require(URL(string: "https://reddit.com/"), "url should parse")
    let subdomain = try require(URL(string: "https://old.reddit.com/r/swift"), "url should parse")

    try expect(rule.matches(root), "bare host rule should match root")
    try expect(rule.matches(subdomain), "bare host rule should match subdomain and any path")
}

func testInvalidRulesAreIgnored() throws {
    try expect(URLRule("") == nil, "empty rules should be ignored")
    try expect(URLRule("# comment") == nil, "comments should be ignored")
    try expect(URLRule("localhost") == nil, "non-domain rules should be ignored")
}

let tests: [(String, () throws -> Void)] = [
    ("hard block domain normalization", testHardBlockDomainsAreNormalizedAndExpandedForWWW),
    ("host variant deduplication", testHostNormalizerDeduplicatesVariants),
    ("path wildcard matching", testPathRuleMatchesHostAndWildcardPath),
    ("bare host URL matching", testPathRuleWithoutPathMatchesWholeHost),
    ("invalid rule rejection", testInvalidRulesAreIgnored)
]

var failures: [String] = []

for (name, test) in tests {
    do {
        try test()
        print("PASS \(name)")
    } catch {
        failures.append("FAIL \(name): \(error)")
    }
}

if failures.isEmpty {
    print("All \(tests.count) core tests passed.")
} else {
    failures.forEach { print($0) }
    exit(1)
}
