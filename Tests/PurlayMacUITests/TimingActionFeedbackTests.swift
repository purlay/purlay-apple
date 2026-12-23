import Foundation
import PurlayKit
import PurlayWords
import Testing

@testable import PurlayMacUI

@MainActor
@Suite("message timing action feedback")
struct TimingActionFeedbackTests {
    @Test("a temporarily closed route has informational copy for the requested action")
    func temporarilyUnavailable() {
        #expect(TimingActionFeedback(SchedulingFailure.temporarilyUnavailable) == .schedulingUnavailable)
        #expect(TimingActionFeedback(ReminderFailure.temporarilyUnavailable) == .remindersUnavailable)
    }

    @Test("unsupported features, validation, access and connectivity say what went wrong")
    func ordinaryFailures() {
        let scheduling: [SchedulingFailure] = [.unavailable, .files, .time, .access, .failed, .sessionChanged]
        let reminders: [ReminderFailure] = [.unavailable, .time, .validation, .access, .failed, .sessionChanged]
        for failure in [scheduling as [any Error], reminders as [any Error]].joined() {
            #expect(TimingActionFeedback(failure) == .failure(EngineWords.timing(failure)))
        }
    }
}
