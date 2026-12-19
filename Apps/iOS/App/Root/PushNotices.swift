import OSLog
import Observation
import PurlayKit
import PurlayWords
import UIKit
import UserNotifications

/// The iPhone's notices from the server's pushes, and the reply typed into one. An Apple Watch mirrors them with their
/// Reply action, so a person can answer from the wrist; the iPhone sends what was typed.
///
/// The system asks for permission only when the person chooses to turn notices on, from a card that says what they are for
/// (`NotificationsCard`), and never again once they have answered.
@MainActor
@Observable
final class PushNotices: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PushNotices()

    /// The server marks a push that opens a conversation with this category (`APNS_CONVERSATION_CATEGORY`).
    nonisolated static let conversationCategory = "purlay.conversation"
    nonisolated static let replyAction = "reply"

    /// The sessions a reply goes through, set once at launch.
    @ObservationIgnored var sessions: WorkspaceSessions?
    /// This device's APNs token, as the server is told it: lowercase hex.
    @ObservationIgnored private(set) var deviceToken: String?
    /// What the person has answered the system's question with, once read; `.notDetermined` until they have answered.
    private(set) var authorization: UNAuthorizationStatus?

    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private let log = Logger(subsystem: "dev.purlay.ios", category: "push")

    /// Whether the card that offers notices shows: only to a person not yet asked, by a server that sends them, until they
    /// say Not Now.
    nonisolated static func offersCard(
        authorization: UNAuthorizationStatus?, serverSendsPushes: Bool, dismissed: Bool
    ) -> Bool {
        authorization == .notDetermined && serverSendsPushes && !dismissed
    }

    /// Whether `model`'s server sends pushes to this app.
    static func serverSendsPushes(_ model: AppModel) -> Bool {
        model.phase == .ready && model.serverInfo?.capabilities?.apnsNotifications == true
    }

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

    /// Registers this device with a server that sends pushes when the person has allowed notices. It never asks: the card
    /// does, when the person chooses to (`turnOn(for:)`).
    func start(for model: AppModel) async {
        let status = await refreshAuthorization()
        guard Self.serverSendsPushes(model) else { return }
        switch status {
        case .authorized, .provisional, .ephemeral: await register(with: model)
        default: break
        }
    }

    /// Reads what the person has answered, which they may also have changed in Settings since.
    @discardableResult
    func refreshAuthorization() async -> UNAuthorizationStatus {
        let status = await center.notificationSettings().authorizationStatus
        authorization = status
        return status
    }

    /// The system's question, asked because the person chose to turn notices on; registers this device when they allow it.
    func turnOn(for model: AppModel) async {
        let allowed: Bool
        do {
            allowed = try await center.requestAuthorization(options: [.alert, .badge, .sound])
        } catch {
            log.error("notification permission was not asked: \(error.localizedDescription, privacy: .public)")
            allowed = false
        }
        await refreshAuthorization()
        guard allowed, Self.serverSendsPushes(model) else { return }
        await register(with: model)
    }

    private func register(with model: AppModel) async {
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
