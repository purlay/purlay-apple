import Foundation

/// Parsed RFC-4180 table extracted from CSV, TSV, or semicolon-delimited text.
public struct CSVTable: Equatable, Sendable {
    public let headers: [String]
    public let rows: [[String]]
    public let delimiter: Character

    public init(headers: [String], rows: [[String]], delimiter: Character) {
        self.headers = headers
        self.rows = rows
        self.delimiter = delimiter
    }
}

/// Bounded RFC-4180 parser for delimited tabular data pasted or received in code blocks.
public enum CSVParser {
    private static let candidateDelimiters: [Character] = [",", "\t", ";"]

    /// Parses delimited tabular text into headers and rows, returning `nil` if the input does not form a valid
    /// consistent multi-column table (at least 2 columns and at least 2 total non-empty rows).
    public static func parse(_ text: String, maxRows: Int = 500, maxColumns: Int = 30) -> CSVTable? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        for delimiter in candidateDelimiters {
            if let table = parseRecords(trimmed, delimiter: delimiter, maxRows: maxRows, maxColumns: maxColumns) {
                return table
            }
        }
        return nil
    }

    /// Stricter check used during paste auto-detection so normal prose containing stray commas stays plain text.
    public static func looksLikeStructuredCSV(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("```") else { return false }
        guard let table = parse(trimmed) else { return false }

        // Require non-empty headers and at least one non-empty value across body rows.
        guard table.headers.allSatisfy({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return false }
        let hasBodyValue = table.rows.contains { row in
            row.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        guard hasBodyValue else { return false }

        if table.headers.count >= 3 {
            return true
        }

        // Two-column tables need at least 2 data rows (3 lines total) and concise header labels without sentence endings.
        guard table.rows.count >= 2 else { return false }
        let conciseHeaders = table.headers.allSatisfy { header in
            let clean = header.trimmingCharacters(in: .whitespaces)
            let words = clean.split(whereSeparator: \.isWhitespace)
            let endsWithSentencePunct = clean.hasSuffix(".") || clean.hasSuffix("!") || clean.hasSuffix("?")
            return clean.count <= 40 && words.count <= 4 && !endsWithSentencePunct
        }
        return conciseHeaders
    }

    private static func parseRecords(
        _ source: String,
        delimiter: Character,
        maxRows: Int,
        maxColumns: Int
    ) -> CSVTable? {
        var records: [[String]] = []
        var currentRow: [String] = []
        var field = ""
        var inQuotes = false

        let chars = Array(source)
        var i = 0

        func finishField() {
            currentRow.append(field)
            field = ""
        }

        func finishRow() {
            finishField()
            if !(currentRow.count == 1 && currentRow[0].trimmingCharacters(in: .whitespaces).isEmpty) {
                records.append(currentRow)
            }
            currentRow = []
        }

        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 2
                        continue
                    }
                    inQuotes = false
                } else {
                    field.append(ch)
                }
            } else {
                if ch == "\"" && field.isEmpty {
                    inQuotes = true
                } else if ch == delimiter {
                    finishField()
                    if currentRow.count >= maxColumns {
                        return nil
                    }
                } else if ch == "\r" {
                    if i + 1 < chars.count && chars[i + 1] == "\n" {
                        i += 1
                    }
                    finishRow()
                    if records.count > maxRows + 1 {
                        return nil
                    }
                } else if ch == "\n" {
                    finishRow()
                    if records.count > maxRows + 1 {
                        return nil
                    }
                } else {
                    field.append(ch)
                }
            }
            i += 1
        }

        if inQuotes {
            return nil
        }

        if !field.isEmpty || !currentRow.isEmpty {
            finishRow()
        }

        guard records.count >= 2 else { return nil }
        let columnCount = records[0].count
        guard columnCount >= 2, columnCount <= maxColumns else { return nil }
        guard records.allSatisfy({ $0.count == columnCount }) else { return nil }

        let headers = records[0].map { $0.trimmingCharacters(in: .whitespaces) }
        let rows = Array(records.dropFirst().prefix(maxRows)).map { row in
            row.map { $0.trimmingCharacters(in: .whitespaces) }
        }
        guard !rows.isEmpty else { return nil }

        return CSVTable(headers: headers, rows: rows, delimiter: delimiter)
    }
}
