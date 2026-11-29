import Foundation
import PurlayContract
import Testing

@testable import Purlay

@Suite("what a search result marks, and how far back a search looks")
struct SearchHighlightTests {
    private func marked(_ content: String, _ query: String) -> [String] {
        let text = SearchHighlight.marked(content, query: query)
        return text.runs.filter { $0.backgroundColor != nil }.map { String(text[$0.range].characters) }
    }

    @Test("each searched word is marked wherever it occurs, whatever the case")
    func marksEveryOccurrence() {
        #expect(marked("Release notes for the release train", "release") == ["Release", "release"])
        #expect(marked("Cut the release on Friday", "friday cut") == ["Cut", "Friday"])
    }

    @Test("Turkish letters are found with or without their accents")
    func marksAcrossAccents() {
        #expect(marked("Üretim planı hazır", "uretim") == ["Üretim"])
        #expect(marked("uretim hatti", "ÜRETİM") == ["uretim"])
    }

    @Test("nothing is marked for no words, or words the text does not hold")
    func marksNothing() {
        #expect(marked("A quiet message", "").isEmpty)
        #expect(marked("A quiet message", "   ").isEmpty)
        #expect(marked("A quiet message", "loud").isEmpty)
    }

    @Test("inline Markdown is drawn, and the words are found in what is drawn")
    func marksInsideMarkdown() {
        let text = SearchHighlight.marked("Ship the **release** now", query: "release")
        #expect(String(text.characters) == "Ship the release now")
        #expect(text.runs.filter { $0.backgroundColor != nil }.count == 1)
    }

    @Test("a period counts back from now, and any time sets no start")
    func periods() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(SearchPeriod.anyTime.since(from: now) == nil)
        #expect(SearchPeriod.pastDay.since(from: now) == Timestamp(now.addingTimeInterval(-86_400)))
        #expect(SearchPeriod.pastWeek.since(from: now) == Timestamp(now.addingTimeInterval(-7 * 86_400)))
        #expect(SearchPeriod.pastMonth.since(from: now) == Timestamp(now.addingTimeInterval(-30 * 86_400)))
    }

    @Test("a search's start says its period again, also days after it was made")
    func periodShown() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(SearchPeriod.showing(since: nil, now: now) == .anyTime)
        for period in [SearchPeriod.pastDay, .pastWeek, .pastMonth] {
            #expect(SearchPeriod.showing(since: period.since(from: now), now: now) == period)
        }
        // A week's search repeated three days later still reaches back past a week: it is not shown as any time.
        let later = now.addingTimeInterval(3 * 86_400)
        #expect(SearchPeriod.showing(since: SearchPeriod.pastWeek.since(from: now), now: later) == .pastMonth)
        #expect(SearchPeriod.showing(since: SearchPeriod.pastDay.since(from: now), now: later) == .pastWeek)
    }
}
