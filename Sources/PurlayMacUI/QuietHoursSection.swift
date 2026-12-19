#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayWords
import SwiftUI

/// Quiet hours, kept on the server (D-234): what would interrupt waits during them, on every device, by the profile's clock.
struct QuietHoursSection: View {
    let model: AppModel
    @State private var start = QuietHoursClock.date(minutes: 22 * 60)
    @State private var end = QuietHoursClock.date(minutes: 8 * 60)

    var body: some View {
        Section {
            Toggle(
                "Hold notifications during quiet hours",
                isOn: Binding(
                    get: { model.quietHours != nil },
                    set: { on in
                        Task {
                            if on {
                                await model.setQuietHours(
                                    from: QuietHoursClock.minutes(of: start), to: QuietHoursClock.minutes(of: end))
                            } else {
                                await model.setQuietHours(from: nil, to: nil)
                            }
                            sync()
                        }
                    })
            )
            .disabled(!model.quietHoursLoaded)
            if model.quietHours != nil {
                DatePicker("Quiet from", selection: $start, displayedComponents: .hourAndMinute)
                DatePicker("Quiet until", selection: $end, displayedComponents: .hourAndMinute)
            }
            Text(SharedWords.quietHoursHint)
                .font(.caption).foregroundStyle(Brand.inkMuted)
        } header: {
            Text(SharedWords.quietHours)
        }
        .task {
            await model.loadQuietHours()
            sync()
        }
        .onChange(of: start) { _, _ in save() }
        .onChange(of: end) { _, _ in save() }
    }

    private func sync() {
        guard let hours = model.quietHours else { return }
        start = QuietHoursClock.date(minutes: hours.from)
        end = QuietHoursClock.date(minutes: hours.to)
    }

    private func save() {
        guard let hours = model.quietHours else { return }
        let from = QuietHoursClock.minutes(of: start)
        let to = QuietHoursClock.minutes(of: end)
        guard from != hours.from || to != hours.to else { return }
        Task {
            if await !model.setQuietHours(from: from, to: to, days: hours.days) { sync() }
        }
    }
}
#endif
