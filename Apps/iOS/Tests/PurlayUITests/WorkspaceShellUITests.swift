import UIKit
import XCTest

/// This test uses a seeded server and a fresh local simulator session. The first listed workspace must
/// allow Chat. The second must omit Chat in the caller's membership.
@MainActor
final class WorkspaceShellUITests: XCTestCase {
    func testAdaptiveShellSwitchesToWorkspaceWithNoChat() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["PURLAY_SHELL_UITEST_SERVER"], !server.isEmpty,
            let session = environment["PURLAY_SHELL_UITEST_SESSION"], !session.isEmpty,
            let chat = environment["PURLAY_SHELL_UITEST_CHAT_WORKSPACE"], !chat.isEmpty,
            let core = environment["PURLAY_SHELL_UITEST_CORE_WORKSPACE"], !core.isEmpty
        else {
            throw XCTSkip("provide the local workspace shell fixture and its names")
        }

        let regular = UIDevice.current.userInterfaceIdiom == .pad
        if regular { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchEnvironment["PURLAY_DEV_SERVER"] = server
        app.launchEnvironment["PURLAY_DEV_RESET"] = "1"
        app.launchEnvironment["PURLAY_DEV_SESSION"] = session
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let switcher = app.buttons["workspace.switcher"]
        XCTAssertTrue(switcher.waitForExistence(timeout: 20), "the seeded session did not open the workspace shell")
        XCTAssertTrue(switcher.label.contains(chat))
        let chatDestination =
            regular
            ? app.descendants(matching: .any)["workspace.sidebar.chat"].firstMatch
            : app.tabBars.buttons["Chat"]
        XCTAssertTrue(chatDestination.exists, "the Chat destination did not use the appropriate navigation")
        let channels = app.descendants(matching: .any)["chat.channels"].firstMatch
        XCTAssertTrue(channels.exists)
        capture("Chat")

        switcher.tap()
        let target = app.buttons[core].firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 5), "the permitted second workspace is missing")
        target.tap()
        let empty = app.staticTexts["No Modules Available"].firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 10), "the core-only workspace did not show its empty state")
        XCTAssertTrue(switcher.label.contains(core))
        XCTAssertFalse(chatDestination.exists)
        XCTAssertFalse(channels.exists)
        capture("Core workspace")

        switcher.tap()
        app.buttons[chat].firstMatch.tap()
        XCTAssertTrue(channels.waitForExistence(timeout: 10))
        XCTAssertTrue(switcher.label.contains(chat))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testVisualAuditWalkthrough() throws {
        guard ProcessInfo.processInfo.environment["PURLAY_VISUAL_AUDIT"] == "1" else {
            throw XCTSkip("visual walkthrough runs on demand with PURLAY_VISUAL_AUDIT=1")
        }

        let app = XCUIApplication()
        app.launchEnvironment["PURLAY_DEMO_PREVIEW"] = "1"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-app.appearance", "light"]
        app.launch()

        let signIn = app.buttons["Sign In"].firstMatch
        if signIn.waitForExistence(timeout: 8) {
            capture("01-welcome")
            signIn.tap()
        }

        let channels = app.descendants(matching: .any)["chat.channels"].firstMatch
        XCTAssertTrue(channels.waitForExistence(timeout: 15), "channel list did not appear after sign in")
        capture("02-channel-list")

        // Open Slack-style left workspace drawer
        let switcher = app.buttons["workspace.switcher"].firstMatch
        if switcher.waitForExistence(timeout: 5) {
            switcher.tap()
            let closeDrawer = app.buttons["workspace.drawer.close"].firstMatch
            if closeDrawer.waitForExistence(timeout: 5) {
                Thread.sleep(forTimeInterval: 0.4)
                capture("02b-workspace-drawer")
                closeDrawer.tap()
                Thread.sleep(forTimeInterval: 0.3)
            }
        }

        // Open #engineering
        let engineering = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "engineering")).firstMatch
        if engineering.waitForExistence(timeout: 5) {
            engineering.tap()
            let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
            _ = composer.waitForExistence(timeout: 8)
            capture("03-engineering")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            _ = channels.waitForExistence(timeout: 5)
        }

        // Open #incidents
        let incidents = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "incidents")).firstMatch
        if incidents.waitForExistence(timeout: 5) {
            incidents.tap()
            let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
            _ = composer.waitForExistence(timeout: 8)
            capture("04-incidents")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            _ = channels.waitForExistence(timeout: 5)
        }

        // Open #launch-campaign
        let launch = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "launch-campaign")).firstMatch
        if launch.waitForExistence(timeout: 5) {
            launch.tap()
            let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
            _ = composer.waitForExistence(timeout: 8)
            Thread.sleep(forTimeInterval: 0.8)
            capture("05-launch-campaign")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            _ = channels.waitForExistence(timeout: 5)
        }

        // Switch through tabs: Inbox, Open Questions, Saved, Search
        let inboxTab = app.tabBars.buttons["Inbox"].firstMatch
        if inboxTab.waitForExistence(timeout: 5) {
            inboxTab.tap()
            let filterMenu = app.descendants(matching: .any)["inbox.filterMenu"].firstMatch
            _ = filterMenu.waitForExistence(timeout: 6)
            capture("06-inbox")
        }

        let topicsTab = app.tabBars.buttons["Open Questions"].firstMatch
        if topicsTab.waitForExistence(timeout: 5) {
            topicsTab.tap()
            Thread.sleep(forTimeInterval: 0.5)
            capture("07-open-questions")
        }

        let savedTab = app.tabBars.buttons["Saved"].firstMatch
        if savedTab.waitForExistence(timeout: 5) {
            savedTab.tap()
            Thread.sleep(forTimeInterval: 0.5)
            capture("08-saved")
        }
    }
}
