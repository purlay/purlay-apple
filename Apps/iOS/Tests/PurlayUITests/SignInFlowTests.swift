import XCTest

/// The sign-in as a person meets it, against a real server. These need one, so each is skipped unless the runner is given
/// `TEST_RUNNER_PURLAY_UITEST_SERVER` (a server this simulator trusts) and, for the second, `TEST_RUNNER_PURLAY_UITEST_SESSION`.
///
/// What is not driven here: approving inside the system browser's page. The sign-in sheet's address bar is read-only and
/// the simulator does not share Safari's cookies with it, so a test cannot sign a person in there. The server's half of
/// that step (authorise, one-time code, token) runs against a real server in purlay-swift's contract tests.
@MainActor
final class SignInFlowTests: XCTestCase {
    private func environment(_ name: String) throws -> String {
        guard let value = ProcessInfo.processInfo.environment[name], !value.isEmpty else {
            throw XCTSkip("set TEST_RUNNER_\(name) to run this against a server")
        }
        return value
    }

    func testTheServersSignInPageOpensAndCancellingReturnsToSignedOut() throws {
        let server = try environment("PURLAY_UITEST_SERVER")
        let app = XCUIApplication()
        app.launchInEnglish(["PURLAY_DEV_SERVER": server, "PURLAY_DEV_RESET": "1"])

        let signIn = app.buttons["Sign In"]
        app.expect(signIn, within: Wait.launch, "the signed-out screen never appeared")
        signIn.tap()

        // The system asks once whether this app may sign in through the server's address.
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Continue"]
        if alert.waitForExistence(timeout: Wait.absence) { alert.tap() }

        // The system's browser sheet draws from a process of its own, as Safari's does.
        app.expect(
            app.staticTexts["Sign in to Purlay"], within: Wait.safarisFirstLaunch,
            "the server's sign-in page never opened")

        app.buttons["Close"].firstMatch.tap()
        app.expect(signIn, "cancelling did not return to the signed-out screen")
    }

    func testAStoredSessionOpensTheSignedInScreen() throws {
        let server = try environment("PURLAY_UITEST_SERVER")
        let session = try environment("PURLAY_UITEST_SESSION")
        let app = XCUIApplication()
        app.launchInEnglish(["PURLAY_DEV_SERVER": server, "PURLAY_DEV_SESSION": session])

        let ready = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier IN %@",
                [
                    "workspace.switcher", "workspace.name", "workspace.emptyMemberships", "workspace.emptyModules",
                ]))
        app.expect(ready.firstMatch, within: Wait.launch, "the workspace shell did not open")
    }
}
