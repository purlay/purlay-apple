import XCTest

/// How long the UI tests wait, in one place. A wait ends as soon as its element is there, so a long one costs a passing test
/// nothing. CI's simulator is new every time and its runners are several times slower than a Mac on a desk; there a single look
/// at the screen can take as long as a limit measured on a fast Mac.
enum Wait {
    /// From the end of the launch to the app's first screen: 20 s were not enough on CI (#69). Not longer, so that an app that
    /// never opens still fails every test within the CI job's own limit.
    static let launch: TimeInterval = 60
    /// A screen, a sheet, a menu or a row, after the press that opens it.
    static let screen: TimeInterval = 30
    /// What the demo or a server says to something sent.
    static let answer: TimeInterval = 30
    /// Safari draws its sheet from a process of its own. The app presents the sheet at once, but where that process has never run
    /// its controls took 9 s on a fast Mac.
    static let safarisFirstLaunch: TimeInterval = 60
    /// Something that is right not to come, or that may be out of sight until the page is scrolled: this wait runs to its end in
    /// a passing test, so it is short.
    static let absence: TimeInterval = 3
    /// An animation that has to end before a picture is taken.
    static let animation: TimeInterval = 0.8
}

@MainActor
extension XCUIApplication {
    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The app on the demo's workspace, signed in, with its first screen up. It needs no server.
    static func openedDemo(file: StaticString = #filePath, line: UInt = #line) -> XCUIApplication {
        let app = XCUIApplication()
        let launch = app.launchInEnglish(["PURLAY_DEMO_PREVIEW": "1", "PURLAY_DEMO_SIGNED_IN": "1"])
        // The signed-in shell: the iPad's sidebar, or the phone's account button.
        let ready = app.descendants(matching: .any)[isPad ? "workspace.switcher" : "account.menu"].firstMatch
        app.expect(
            ready, within: Wait.launch, "the demo never opened (its launch took \(Int(launch)) s)", file: file,
            line: line)
        return app
    }

    /// Launches in English and says how many seconds that took. An iPad lies on its side, where the sidebar stands beside the
    /// page it opens.
    @discardableResult
    func launchInEnglish(_ environment: [String: String], arguments: [String] = []) -> TimeInterval {
        if Self.isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        launchEnvironment = environment
        launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        let start = Date.now
        launch()
        return Date.now.timeIntervalSince(start)
    }

    /// Waits for the element, and fails with the problem and what was on the screen instead.
    func expect(
        _ element: XCUIElement, within limit: TimeInterval = Wait.screen, _ problem: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        // Asked first: `waitForExistence` takes a second before its first look, even for an element that is there.
        if element.exists { return }
        let start = Date.now
        if element.waitForExistence(timeout: limit) { return }
        let waited = Int(Date.now.timeIntervalSince(start))
        XCTFail("\(problem); after \(waited) s \(whatIsOnTheScreen)", file: file, line: line)
    }

    /// In a few words: the log cuts a failure's message short, long before an element tree says it.
    var whatIsOnTheScreen: String {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.exists { return "the system asks: \(alert.label)" }
        guard state == .runningForeground else { return "the app is not in front (state \(state.rawValue))" }
        guard let app = try? snapshot() else { return "the app does not answer" }
        let telling: Set<XCUIElement.ElementType> = [.staticText, .button, .navigationBar, .alert]
        var words: [String] = []
        func read(_ element: any XCUIElementSnapshot) {
            let word = String(element.label.prefix(30))
            if telling.contains(element.elementType), !word.isEmpty, !words.contains(word),
                app.frame.contains(CGPoint(x: element.frame.midX, y: element.frame.midY))
            {
                words.append(word)
            }
            element.children.forEach(read)
        }
        read(app)
        return words.isEmpty ? "the screen has no words" : "the screen says \(words.prefix(8).joined(separator: " | "))"
    }
}
