import Foundation
import Testing

/// A string literal in `Text("…")` is a localization key, which SwiftUI typesets as Chinese; with 霞鹜文楷 that opens a
/// half-square gap after "，" "：" "、". Copy with punctuation inside is written `Text(verbatim:)` instead, or, when it
/// interpolates other `Text`, marked `.tightPunctuation()` (see `Typography.swift`).
struct PunctuationTests {
    @Test func punctuatedCopyIsNeverALocalizedLiteral() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources")
        // `Text(` that isn't verbatim, with a punctuated literal before any other parenthesis: `Text("…")`,
        // `Text(flag ? "…" : "…")`, `Text(value.map { "…" } ?? "…")`.
        let literal = try Regex(#"\bText\((?!verbatim:)[^()]*"(?:[^"\\]|\\.)*[，、：；。！？](?:[^"\\]|\\.)+""#)
        var offenders: [String] = []
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" && !$0.path.contains("/Gallery/") } ?? []
        for file in files {
            for (number, line) in try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            where line.contains(literal) && !line.contains(".tightPunctuation()") {
                offenders.append("\(file.lastPathComponent):\(number + 1)")
            }
        }
        #expect(!files.isEmpty)
        #expect(offenders.isEmpty, "Use Text(verbatim:) for copy with punctuation inside: \(offenders)")
    }
}
