import Foundation
import Testing

/// Sheet commands share the close and confirm components in SystemControls.
struct SheetButtonTests {
    static func worded() throws -> Regex<AnyRegexOutput> {
        try Regex(#"ToolbarItem(?:Group)?\(placement: \.cancellationAction\)(?!\s*\{\s*InkCloseButton)|"(?:取消|关闭|完成)"(?!\)?\s*,\s*role: \.cancel\)\s*\{\s*\})"#)
    }

    @Test(arguments: [
        (#"ToolbarItem(placement: .cancellationAction) { Button(L10n.tr("取消")) { dismiss() } }"#, true),
        (#"ToolbarItem(placement: .topBarLeading) { Button(L10n.tr("取消"), role: .cancel) { dismiss() } }"#, true),
        (#".inkToolbar { Button(L10n.tr("关闭"), role: .cancel) { dismiss() } }"#, true),
        (#"ToolbarItem(placement: .cancellationAction) { InkCloseButton { dismiss() } }"#, false),
        (#".alert(title, isPresented: $asking) { Button(L10n.tr("取消"), role: .cancel) {} }"#, false),
    ])
    func spotsAWordedWayOut(line: String, isWorded: Bool) throws {
        #expect(line.contains(try Self.worded()) == isWorded)
    }

    @Test func waysOutAreNotWords() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..")
        let worded = try Self.worded()
        var found: [String: Int] = [:]
        for folder in ["Kit/Sources", "App/Sources", "App/Shared", "App/Widget"] {
            let files = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
            #expect(!files.isEmpty, "Nothing to check in \(folder)")
            for file in files where !["SheetClose.swift", "SystemControls.swift"].contains(file.lastPathComponent) {
                let text = try String(contentsOf: file, encoding: .utf8)
                let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
                // The cancel spot holding 取消 matches twice; a line counts once.
                for line in Set(text.matches(of: worded).map { text[..<$0.range.lowerBound].count(where: \.isNewline) }) {
                    found["\(file.lastPathComponent): \(lines[line].trimmingCharacters(in: .whitespaces))", default: 0] += 1
                }
            }
        }
        #expect(found.isEmpty, "Use sheetCloseButton or sheetConfirmButton: \(found.keys.sorted())")
    }
}
