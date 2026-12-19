import Foundation
import PurlayContract

extension AppModel {
    // MARK: Quiet hours (D-234): kept on the server, read on the profile's clock, held back as Deep Work holds

    /// Reads the person's quiet hours and the profile time zone they are read in.
    public func loadQuietHours() async {
        guard let api else { return }
        do {
            let setting = try await api.getMyQuietHours()
            quietHours = setting.quietHours
            quietHoursZone = setting.timeZone
            quietHoursLoaded = true
        } catch {
            // Left as it was: the screen shows what it last knew, and saving still answers in words.
            environment.log.session.error(
                "quiet hours not read: \((error as? APIError)?.code.rawValue ?? "transport", privacy: .public)")
        }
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
        quietHours = hours
        do {
            let setting = try await api.setMyQuietHours(body: SetQuietHoursRequest(quietHours: hours))
            quietHours = setting.quietHours
            quietHoursZone = setting.timeZone
            return true
        } catch {
            quietHours = previous
            say(.quietHoursFailed)
            return false
        }
    }
}
