import Foundation
import PurlayContract

extension AppModel {
    /// Tells the server this device's APNs token, so its notices reach the iPhone (and the Apple Watch that mirrors it).
    /// Returns whether the server took it; a server without the capability is not asked.
    @discardableResult
    public func registerPushDevice(token: String) async -> Bool {
        guard phase == .ready, let api, serverInfo?.capabilities?.apnsNotifications == true else { return false }
        do {
            try await api.registerApnsDevice(body: ApnsDeviceRequest(deviceToken: token))
            return true
        } catch {
            environment.log.attention.error(
                "the server did not take this device's push token: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    /// Takes this device's registration back before signing out, so a signed-out phone is told nothing more.
    public func removePushDevice(token: String?) async {
        guard let api, serverInfo?.capabilities?.apnsNotifications == true else { return }
        do {
            try await api.removeApnsDevice(body: RemoveApnsDeviceRequest(deviceToken: token))
        } catch {
            environment.log.attention.error(
                "the server did not drop this device's push token: \(String(describing: error), privacy: .public)")
        }
    }
}
