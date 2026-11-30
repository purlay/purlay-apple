import OSLog
import PurlayKit
import PurlayWords
import UIKit
import UserNotifications

/// The iPhone's notices from the server's pushes, and the reply typed into one. An Apple Watch mirrors them with their
/// Reply action, so a person can answer from the wrist; the iPhone sends what was typed.
@MainActor
final class PushNotices: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PushNotices()

    /// The server marks a push that opens a conversation with this category (`APNS_CONVERSATION_CATEGORY`).
    nonisolated static let conversationCategory = "purlay.conversation"
    nonisolated static let replyAction = "reply"

    /// The sessions a reply goes through, set once at launch.
    var sessions: WorkspaceSessions?
    /// This device's APNs token, as the server is told it: lowercase hex.
    private(set) var deviceToken: String?

    private let center = UNUserNotificationCenter.current()
    private let log = Logger(subsystem: "dev.purlay.ios", category: "push")

    func install() {
        center.delegate = self
        let reply = UNTextInputNotificationAction(
            identifier: Self.replyAction, title: String(localized: SharedWords.reply), options: [],
            textInputButtonTitle: String(localized: SharedWords.send),
            textInputPlaceholder: String(localized: Words.writeMessage))
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.conversationCategory, actions: [reply], intentIdentifiers: [])
        ])
    }

    /// Asks once, after the person is signed in to a server that sends pushes, and registers this device with it.
    func start(for model: AppModel) async {
        guard model.phase == .ready, model.serverInfo?.capabilities?.apnsNotifications == true else { return }
        let status = await center.notificationSettings().authorizationStatus
        let allowed: Bool
        switch status {
        case .authorized, .provisional, .ephemeral: allowed = true
        case .notDetermined:
            allowed = (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        default: allowed = false
        }
        guard allowed else { return }
        if let deviceToken {
            await model.registerPushDevice(token: deviceToken)
        } else {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    func registered(_ token: Data) {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        deviceToken = hex
        guard let model = sessions?.active else { return }
        Task { await model.registerPushDevice(token: hex) }
    }

    func failedToRegister(_ error: any Error) {
        log.error("this device has no push token: \(error.localizedDescription, privacy: .public)")
    }

    // MARK: UNUserNotificationCenterDelegate

    /// In front, the app already shows what arrives live; the notice waits in Notification Center instead of covering it.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let path = response.notification.request.content.userInfo["url"] as? String else { return }
        switch response.actionIdentifier {
        case Self.replyAction:
            guard let text = (response as? UNTextInputNotificationResponse)?.userText else { return }
            await reply(text, toPush: path)
        case UNNotificationDefaultActionIdentifier:
            await open(push: path)
        default:
            break
        }
    }

    /// The notice itself was tapped: the app opens on its conversation.
    private func open(push path: String) async {
        await sessions?.open(push: path)
    }

    private func reply(_ text: String, toPush path: String) async {
        guard let sessions else { return }
        if !(await sessions.reply(text, toPush: path)) {
            log.notice("a reply from a notice was kept as a draft")
        }
    }
}

/// What UIKit tells the app about its push registration.
final class PushAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        PushNotices.shared.install()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        PushNotices.shared.registered(token)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        PushNotices.shared.failedToRegister(error)
    }
}
