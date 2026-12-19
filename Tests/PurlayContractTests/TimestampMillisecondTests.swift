import Foundation
import Testing

@testable import PurlayContract

@Suite("a timestamp keeps its milliseconds")
struct TimestampMillisecondTests {
    @Test("a server timestamp read and written back is the same instant to the millisecond (expectedUpdatedAt)")
    func millisecondsRoundTrip() throws {
        var mismatches: [String] = []
        for ms in 0..<1000 {
            let text = String(format: "2026-12-19T10:21:17.%03dZ", ms)
            let read = try JSONDecoder().decode(Timestamp.self, from: Data("\"\(text)\"".utf8))
            let written = String(decoding: try JSONEncoder().encode(read), as: UTF8.self)
            if written != "\"\(text)\"" { mismatches.append("\(text) -> \(written)") }
        }
        #expect(mismatches.isEmpty, "\(mismatches.count) of 1000, first: \(mismatches.prefix(3))")
    }
}

@Suite("a timestamp made here")
struct TimestampMadeHereTests {
    @Test("an instant made here is spelled to the nearest millisecond")
    func roundsToMillisecond() {
        for ms in [0, 1, 2, 499, 998, 999] {
            let date = Date(timeIntervalSince1970: 1_797_000_000 + Double(ms) / 1000)
            #expect(Timestamp(date).description.hasSuffix(String(format: ".%03dZ", ms)))
        }
    }
}
