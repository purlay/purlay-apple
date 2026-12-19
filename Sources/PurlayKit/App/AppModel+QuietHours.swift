import Foundation
import PurlayContract

extension AppModel {
    // MARK: Quiet hours (D-234): kept on the server, read on the profile's clock, held back as Deep Work holds

    /// Reads the person's quiet hours and the profile time zone they are read in.
    public func loadQuietHours() async {
        guard let api else { return }
        let context = contextGeneration
        do {
            let setting = try await api.getMyQuietHours()
            guard context == contextGeneration else { return }
            quietHours = setting.quietHours
            quietHoursZone = setting.timeZone
            quietHoursLoaded = true
        } catch {
            // Left as it was: the screen shows what it last knew, and saving still answers in words.
            environment.log.session.error(
                "quiet hours not read: \((error as? APIError)?.code.rawValue ?? "transport", privacy: .public)")
        }
    }

    /// Forgets what was read, when the session ends.
    func clearQuietHours() {
        quietHours = nil
        quietHoursZone = nil
        quietHoursLoaded = false
    }

    /// Sets (or, with `nil`, removes) the person's quiet hours. `from` and `to` are minutes after midnight; equal ends are
    /// refused here as the server refuses them. Every day of the week when `days` is empty.
    @discardableResult
    public func setQuietHours(from: Int?, to: Int?, days: [Int] = Array(0...6)) async -> Bool {
        guard let api else { return false }
        let hours: QuietHours?
        if let from, let to {
            guard from != to, (0..<1_440).contains(from), (0..<1_440).contains(to) else {
                say(.quietHoursFailed)
                return false
            }
            hours = QuietHours(days: days.isEmpty ? Array(0...6) : days, from: from, to: to)
        } else {
            hours = nil
        }
        let previous = quietHours
        let context = contextGeneration
        quietHours = hours
        do {
            let setting = try await api.setMyQuietHours(body: SetQuietHoursRequest(quietHours: hours))
            // An answer for a session that has ended is not for whoever is signed in now.
            guard context == contextGeneration else { return false }
            quietHours = setting.quietHours
            quietHoursZone = setting.timeZone
            quietHoursLoaded = true
            return true
        } catch {
            guard context == contextGeneration else { return false }
            quietHours = previous
            say(.quietHoursFailed)
            return false
        }
    }
}
