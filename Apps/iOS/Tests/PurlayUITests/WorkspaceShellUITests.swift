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

        let regular = XCUIApplication.isPad
        let app = XCUIApplication()
        app.launchInEnglish(["PURLAY_DEV_SERVER": server, "PURLAY_DEV_RESET": "1", "PURLAY_DEV_SESSION": session])

        let switcher = app.buttons["workspace.switcher"]
        app.expect(switcher, within: Wait.launch, "the seeded session did not open the workspace shell")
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
        app.expect(target, "the permitted second workspace is missing")
        target.tap()
        let empty = app.staticTexts["No Modules Available"].firstMatch
        app.expect(empty, "the core-only workspace did not show its empty state")
        XCTAssertTrue(switcher.label.contains(core))
        XCTAssertFalse(chatDestination.exists)
        XCTAssertFalse(channels.exists)
        capture("Core workspace")

        switcher.tap()
        app.buttons[chat].firstMatch.tap()
        app.expect(channels, "the first workspace did not come back")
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
        app.launchInEnglish(["PURLAY_DEMO_PREVIEW": "1"], arguments: ["-app.appearance", "light"])

        let signIn = app.buttons["Sign In"].firstMatch
        app.expect(signIn, within: Wait.launch, "the welcome screen never appeared")
        capture("01-welcome")
        signIn.tap()

        let channels = app.descendants(matching: .any)["chat.channels"].firstMatch
        app.expect(channels, "channel list did not appear after sign in")
        capture("02-channel-list")

        // Open Slack-style left workspace drawer
        let switcher = app.buttons["workspace.switcher"].firstMatch
        if switcher.waitForExistence(timeout: Wait.absence) {
            switcher.tap()
            let closeDrawer = app.buttons["workspace.drawer.close"].firstMatch
            if closeDrawer.waitForExistence(timeout: Wait.absence) {
                Thread.sleep(forTimeInterval: Wait.animation)
                capture("02b-workspace-drawer")
                closeDrawer.tap()
                Thread.sleep(forTimeInterval: Wait.animation)
            }
        }

        // Open #engineering
        let engineering = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "engineering")).firstMatch
        if engineering.waitForExistence(timeout: Wait.absence) {
            engineering.tap()
            let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
            _ = composer.waitForExistence(timeout: Wait.screen)
            capture("03-engineering")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            _ = channels.waitForExistence(timeout: Wait.screen)
        }

        // Open #incidents
        let incidents = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "incidents")).firstMatch
        if incidents.waitForExistence(timeout: Wait.absence) {
            incidents.tap()
            let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
            _ = composer.waitForExistence(timeout: Wait.screen)
            capture("04-incidents")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            _ = channels.waitForExistence(timeout: Wait.screen)
        }

        // Open #launch-campaign
        let launch = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "launch-campaign")).firstMatch
        if launch.waitForExistence(timeout: Wait.absence) {
            launch.tap()
            let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
            _ = composer.waitForExistence(timeout: Wait.screen)
            Thread.sleep(forTimeInterval: Wait.animation)
            capture("05-launch-campaign")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            _ = channels.waitForExistence(timeout: Wait.screen)
        }

        // Switch through tabs: Inbox, Open Questions, Saved, Search
        let inboxTab = app.tabBars.buttons["Inbox"].firstMatch
        if inboxTab.waitForExistence(timeout: Wait.absence) {
            inboxTab.tap()
            let filterMenu = app.descendants(matching: .any)["inbox.filterMenu"].firstMatch
            _ = filterMenu.waitForExistence(timeout: Wait.screen)
            capture("06-inbox")
        }

        let topicsTab = app.tabBars.buttons["Open Questions"].firstMatch
        if topicsTab.waitForExistence(timeout: Wait.absence) {
            topicsTab.tap()
            Thread.sleep(forTimeInterval: Wait.animation)
            capture("07-open-questions")
        }

        let savedTab = app.tabBars.buttons["Saved"].firstMatch
        if savedTab.waitForExistence(timeout: Wait.absence) {
            savedTab.tap()
            Thread.sleep(forTimeInterval: Wait.animation)
            capture("08-saved")
        }
    }
}
