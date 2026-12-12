import Foundation
import Testing

@testable import PurlayKit

@Suite("Structured paste and highlighting")
struct StructuredPasteTests {
    @Test("parses RFC-4180 CSV with quoted commas and escaped double quotes")
    func parsesQuotedCSV() {
        let csv = """
            name,role,notes
            "Yilmaz, Ada",Staff Engineer,"Owns ""Purlay"" tokens"
            "Kaya, Deniz",Product Designer,Ships iOS shell
            """
        let table = CSVParser.parse(csv)
        #expect(table != nil)
        #expect(table?.delimiter == ",")
        #expect(table?.headers == ["name", "role", "notes"])
        #expect(table?.rows.count == 2)
        #expect(table?.rows[0] == ["Yilmaz, Ada", "Staff Engineer", "Owns \"Purlay\" tokens"])
        #expect(table?.rows[1] == ["Kaya, Deniz", "Product Designer", "Ships iOS shell"])
    }

    @Test("parses tab-delimited TSV and semicolon-delimited CSV")
    func parsesTSVAndSemicolon() {
        let tsv = "service\tlatency_ms\tstatus\napi\t18\tok\nworker\t42\twarn"
        let tsvTable = CSVParser.parse(tsv)
        #expect(tsvTable?.delimiter == "\t")
        #expect(tsvTable?.headers == ["service", "latency_ms", "status"])
        #expect(tsvTable?.rows.count == 2)

        let semi = "id;city;country\n1;Istanbul;TR\n2;Ankara;TR"
        let semiTable = CSVParser.parse(semi)
        #expect(semiTable?.delimiter == ";")
        #expect(semiTable?.rows.count == 2)
    }

    @Test("rejects prose sentences with stray commas from structured CSV detection")
    func rejectsProseWithCommas() {
        let prose = "Hello team, please review this PR.\nAfter lunch, we can deploy the build."
        #expect(!CSVParser.looksLikeStructuredCSV(prose))
        #expect(ComposerText.detectStructuredPaste(prose) == nil)
    }

    @Test("detects valid JSON objects and arrays and pretty-prints them into fenced json blocks")
    func detectsAndFormatsJSON() {
        let rawObject = #"{"z":false,"a":1,"name":"Purlay"}"#
        let detected = ComposerText.detectStructuredPaste(rawObject)
        #expect(detected?.kind == .json)
        #expect(detected?.formatted.hasPrefix("```json\n") == true)
        #expect(detected?.formatted.contains("\"a\" : 1") == true)
        #expect(detected?.formatted.hasSuffix("\n```") == true)

        let rawArray = #"[1,2,3]"#
        let arrayDetected = ComposerText.detectStructuredPaste(rawArray)
        #expect(arrayDetected?.kind == .json)
        #expect(arrayDetected?.formatted.hasPrefix("```json\n") == true)

        #expect(ComposerText.detectStructuredPaste("{not json}") == nil)
    }

    @Test("detects structured CSV paste and wraps it in a fenced csv block")
    func detectsCSV() {
        let csv = "key,owner,state\nPRL-1,Ada,In Progress\nPRL-2,Deniz,Done"
        let detected = ComposerText.detectStructuredPaste(csv)
        #expect(detected?.kind == .csv)
        #expect(detected?.formatted == "```csv\nkey,owner,state\nPRL-1,Ada,In Progress\nPRL-2,Deniz,Done\n```")
    }

    @Test("highlights JSON object keys distinctly from string values")
    func highlightsJSONKeys() {
        let json = #"{"name": "Purlay", "count": 42, "active": true}"#
        let tokens = SyntaxHighlighter.tokens(json, language: "json")
        #expect(tokens.map(\.text).joined() == json)
        #expect(tokens.contains { $0 == SyntaxToken(kind: .function, text: "\"name\"") })
        #expect(tokens.contains { $0 == SyntaxToken(kind: .string, text: "\"Purlay\"") })
        #expect(tokens.contains { $0 == SyntaxToken(kind: .function, text: "\"count\"") })
        #expect(tokens.contains { $0 == SyntaxToken(kind: .number, text: "42") })
        #expect(tokens.contains { $0 == SyntaxToken(kind: .keyword, text: "true") })
    }
}
