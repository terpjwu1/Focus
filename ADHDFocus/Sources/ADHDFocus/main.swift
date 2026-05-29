import AppKit
import ADHDFocusCore
import Foundation

final class HostsBlocker {
    enum HostsBlockerError: Error, LocalizedError {
        case missingScript
        case commandFailed(String)

        var errorDescription: String? {
            switch self {
            case .missingScript:
                return "The bundled hosts helper script could not be found."
            case .commandFailed(let output):
                return output.isEmpty ? "The hosts helper command failed." : output
            }
        }
    }

    private var scriptURL: URL? {
        Bundle.main.url(forResource: "adhd-focus-hosts", withExtension: "sh")
    }

    func apply(domains: [String]) throws {
        guard let scriptURL else { throw HostsBlockerError.missingScript }

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("adhd-focus-domains-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        try domains.joined(separator: "\n").write(to: tempURL, atomically: true, encoding: .utf8)
        try runAsAdmin("/bin/sh \(shellQuote(scriptURL.path)) apply \(shellQuote(tempURL.path))")
    }

    func clear() throws {
        guard let scriptURL else { throw HostsBlockerError.missingScript }
        try runAsAdmin("/bin/sh \(shellQuote(scriptURL.path)) clear")
    }

    private func runAsAdmin(_ shellCommand: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [
            "-e",
            "do shell script \(appleScriptString(shellCommand)) with administrator privileges"
        ]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            throw HostsBlockerError.commandFailed(output)
        }
    }

    private func shellQuote(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\\''"))'"
    }

    private func appleScriptString(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\""
    }
}

@MainActor
final class BrowserController {
    enum BrowserKind {
        case chromium
        case safari
    }

    struct Browser {
        let bundleID: String
        let kind: BrowserKind
    }

    private let browsers: [String: Browser] = [
        "com.google.Chrome": Browser(bundleID: "com.google.Chrome", kind: .chromium),
        "com.google.Chrome.beta": Browser(bundleID: "com.google.Chrome.beta", kind: .chromium),
        "com.google.Chrome.canary": Browser(bundleID: "com.google.Chrome.canary", kind: .chromium),
        "com.brave.Browser": Browser(bundleID: "com.brave.Browser", kind: .chromium),
        "com.brave.Browser.beta": Browser(bundleID: "com.brave.Browser.beta", kind: .chromium),
        "company.thebrowser.Browser": Browser(bundleID: "company.thebrowser.Browser", kind: .chromium),
        "com.operasoftware.Opera": Browser(bundleID: "com.operasoftware.Opera", kind: .chromium),
        "com.apple.Safari": Browser(bundleID: "com.apple.Safari", kind: .safari),
        "com.apple.SafariTechnologyPreview": Browser(bundleID: "com.apple.SafariTechnologyPreview", kind: .safari)
    ]

    func frontmostSupportedBrowser() -> Browser? {
        guard let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else {
            return nil
        }
        return browsers[bundleID]
    }

    func currentURL(in browser: Browser) -> URL? {
        let script: String
        switch browser.kind {
        case .chromium:
            script = """
            tell application id "\(browser.bundleID)"
                if (count of windows) is 0 then return ""
                return URL of active tab of front window
            end tell
            """
        case .safari:
            script = """
            tell application id "\(browser.bundleID)"
                if (count of windows) is 0 then return ""
                return URL of current tab of front window
            end tell
            """
        }

        guard let output = runAppleScript(script), let url = URL(string: output) else {
            return nil
        }
        return url
    }

    func redirect(_ browser: Browser, to url: URL) {
        let target = url.absoluteString.replacingOccurrences(of: "\"", with: "\\\"")
        let script: String

        switch browser.kind {
        case .chromium:
            script = """
            tell application id "\(browser.bundleID)"
                if (count of windows) is 0 then return
                set URL of active tab of front window to "\(target)"
            end tell
            """
        case .safari:
            script = """
            tell application id "\(browser.bundleID)"
                if (count of windows) is 0 then return
                set URL of current tab of front window to "\(target)"
            end tell
            """
        }

        _ = runAppleScript(script)
    }

    private func runAppleScript(_ script: String) -> String? {
        var error: NSDictionary?
        guard let appleScript = NSAppleScript(source: script) else { return nil }
        let descriptor = appleScript.executeAndReturnError(&error)

        if let error {
            NSLog("ADHD Focus AppleScript failed: \(error)")
            return nil
        }

        return descriptor.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

@MainActor
final class FocusEngine: NSObject {
    private let configStore: ConfigStore
    private let hostsBlocker = HostsBlocker()
    private let browserController = BrowserController()
    private var config: FocusConfig
    private var urlRules: [URLRule] = []
    private var pollTimer: Timer?
    private var countdownTimer: Timer?
    private var endDate: Date?
    private var lastRedirectedURL: URL?

    var onStateChanged: (() -> Void)?
    private(set) var isActive = false

    init(configStore: ConfigStore) {
        self.configStore = configStore
        self.config = configStore.load()
        super.init()
        reloadRules()
    }

    func start(minutes: Int) throws {
        config = configStore.load()
        reloadRules()

        let domains = HostNormalizer.domains(from: config.hardBlockedDomains)
        try hostsBlocker.apply(domains: domains)

        endDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        isActive = true
        startMonitoring()
        onStateChanged?()
    }

    func stop() throws {
        pollTimer?.invalidate()
        countdownTimer?.invalidate()
        pollTimer = nil
        countdownTimer = nil
        endDate = nil
        lastRedirectedURL = nil
        isActive = false
        try hostsBlocker.clear()
        onStateChanged?()
    }

    func reloadConfig() {
        config = configStore.load()
        reloadRules()
        onStateChanged?()
    }

    func remainingText() -> String {
        guard let endDate, isActive else { return "Off" }
        let remaining = max(0, Int(endDate.timeIntervalSinceNow.rounded(.up)))
        return String(format: "%02d:%02d", remaining / 60, remaining % 60)
    }

    private func reloadRules() {
        urlRules = config.smartBlockedURLs.compactMap(URLRule.init)
    }

    private func startMonitoring() {
        pollTimer?.invalidate()
        countdownTimer?.invalidate()

        pollTimer = Timer.scheduledTimer(
            timeInterval: config.browserPollIntervalSeconds,
            target: self,
            selector: #selector(handlePollTimer),
            userInfo: nil,
            repeats: true
        )

        countdownTimer = Timer.scheduledTimer(
            timeInterval: 1,
            target: self,
            selector: #selector(handleCountdownTimer),
            userInfo: nil,
            repeats: true
        )

        pollBrowser()
        tick()
    }

    @objc private func handlePollTimer(_ timer: Timer) {
        pollBrowser()
    }

    @objc private func handleCountdownTimer(_ timer: Timer) {
        tick()
    }

    private func tick() {
        guard isActive else { return }
        if let endDate, Date() >= endDate {
            do {
                try stop()
            } catch {
                showAlert(title: "Could Not Stop Focus", message: error.localizedDescription)
            }
            return
        }

        onStateChanged?()
        enforceBlockedApps()
    }

    private func pollBrowser() {
        guard isActive, let browser = browserController.frontmostSupportedBrowser(), let url = browserController.currentURL(in: browser) else {
            return
        }

        guard !url.isFileURL, url != lastRedirectedURL else { return }
        guard let matchingRule = urlRules.first(where: { $0.matches(url) }) else { return }

        let blockedURL = blockPageURL(originalURL: url, rule: matchingRule.rawValue)
        lastRedirectedURL = blockedURL
        browserController.redirect(browser, to: blockedURL)
    }

    private func blockPageURL(originalURL: URL, rule: String) -> URL {
        let blockURL = Bundle.main.url(forResource: "block", withExtension: "html")!
        var components = URLComponents(url: blockURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "url", value: originalURL.absoluteString),
            URLQueryItem(name: "rule", value: rule),
            URLQueryItem(name: "remaining", value: remainingText())
        ]
        return components.url ?? blockURL
    }

    private func enforceBlockedApps() {
        let blockedIDs = Set(config.blockedAppBundleIDs)
        guard !blockedIDs.isEmpty else { return }

        for app in NSWorkspace.shared.runningApplications {
            guard let bundleID = app.bundleIdentifier, blockedIDs.contains(bundleID) else { continue }
            app.terminate()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let configStore = ConfigStore()
    private lazy var engine = FocusEngine(configStore: configStore)
    private let launchStartMinutes: Int?

    override init() {
        launchStartMinutes = Self.parseLaunchStartMinutes()
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        engine.onStateChanged = { [weak self] in self?.refreshStatusItem() }
        refreshStatusItem()

        if let launchStartMinutes {
            start(minutes: launchStartMinutes)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if engine.isActive {
            try? engine.stop()
        }
    }

    private func refreshStatusItem() {
        statusItem.button?.title = engine.isActive ? "Focus \(engine.remainingText())" : "Focus"
        statusItem.menu = makeMenu()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: engine.isActive ? "Focusing: \(engine.remainingText())" : "Not Focusing", action: nil, keyEquivalent: "")
        menu.addItem(.separator())

        if engine.isActive {
            menu.addItem(withTitle: "Stop Focus", action: #selector(stopFocus), keyEquivalent: "")
        } else {
            menu.addItem(withTitle: "Start 25 Minutes", action: #selector(start25), keyEquivalent: "")
            menu.addItem(withTitle: "Start 50 Minutes", action: #selector(start50), keyEquivalent: "")
            menu.addItem(withTitle: "Start 90 Minutes", action: #selector(start90), keyEquivalent: "")
        }

        menu.addItem(.separator())
        menu.addItem(withTitle: "Open Config", action: #selector(openConfig), keyEquivalent: ",")
        menu.addItem(withTitle: "Reload Config", action: #selector(reloadConfig), keyEquivalent: "r")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "q")

        for item in menu.items {
            item.target = self
        }

        return menu
    }

    @objc private func start25() {
        start(minutes: 25)
    }

    @objc private func start50() {
        start(minutes: 50)
    }

    @objc private func start90() {
        start(minutes: 90)
    }

    private func start(minutes: Int) {
        do {
            try engine.start(minutes: minutes)
        } catch {
            showAlert(title: "Could Not Start Focus", message: error.localizedDescription)
        }
    }

    @objc private func stopFocus() {
        do {
            try engine.stop()
        } catch {
            showAlert(title: "Could Not Stop Focus", message: error.localizedDescription)
        }
    }

    @objc private func openConfig() {
        _ = configStore.load()
        NSWorkspace.shared.open(configStore.configURL)
    }

    @objc private func reloadConfig() {
        engine.reloadConfig()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private static func parseLaunchStartMinutes() -> Int? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--start-minutes") else {
            return nil
        }

        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex, let minutes = Int(arguments[valueIndex]), minutes > 0 else {
            return nil
        }

        return minutes
    }
}

@MainActor
func showAlert(title: String, message: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.alertStyle = .warning
    alert.runModal()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
