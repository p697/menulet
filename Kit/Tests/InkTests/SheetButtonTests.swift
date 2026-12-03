import Foundation
import Testing

/// A sheet's way out is the system's "×" (`.sheetCloseButton`, `GlassCloseButton`) and a toolbar "done" its "✓"
/// (`.sheetConfirmButton`), never the words 取消, 关闭 or 完成 (design.md, 弹层). The check reads source text,
/// so it doesn't guess how a button is built: those three keys may only title a `role: .cancel` button with no action,
/// which is an alert's or dialog's cancel (they close themselves; a toolbar's would have to dismiss), and the cancel
/// spot may only hold the system's ×.
struct SheetButtonTests {
    /// Worded ways out still waiting, by file and line text, with what they wait for. A line that is fixed or reworded
    /// fails this test until its entry goes too, and a copy of a waiting line counts as new. Text can't tell lines
    /// apart, though: fixing one while adding the same line to that file goes unseen.
    static let pending: [String: String] = [
        #"CabinetContainer.swift: Button(L10n.tr("完成")) { withAnimation(.easeOut(duration: 0.25)) { self.selection = nil } }"#:
            "Not a sheet: leaves the cabinet's selection mode. Waits for the call on ✓, × or a word (design.md, 多选); 1D then follows it",
    ]

    /// The cancel spot holding anything but the system's close button, or 取消, 关闭 or 完成 on anything but an alert's
    /// cancel.
    static func worded() throws -> Regex<AnyRegexOutput> {
        try Regex(#"ToolbarItem(?:Group)?\(placement: \.cancellationAction\)(?!\s*\{\s*Button\(role: \.close)|"(?:取消|关闭|完成)"(?!\)?\s*,\s*role: \.cancel\)\s*\{\s*\})"#)
    }

    @Test(arguments: [
        (#"ToolbarItem(placement: .cancellationAction) { Button(L10n.tr("取消")) { dismiss() } }"#, true),
        (#"ToolbarItem(placement: .topBarLeading) { Button(L10n.tr("取消"), role: .cancel) { dismiss() } }"#, true),
        (#".toolbar { Button(L10n.tr("关闭"), role: .cancel) { dismiss() } }"#, true),
        (#"ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }"#, false),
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
            for file in files {
                let text = try String(contentsOf: file, encoding: .utf8)
                let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
                // The cancel spot holding 取消 matches twice; a line counts once.
                for line in Set(text.matches(of: worded).map { text[..<$0.range.lowerBound].count(where: \.isNewline) }) {
                    found["\(file.lastPathComponent): \(lines[line].trimmingCharacters(in: .whitespaces))", default: 0] += 1
                }
            }
        }
        #expect(found == Self.pending.mapValues { _ in 1 }, """
            Leave by the system's × (.sheetCloseButton, Button(role: .close)) and confirm by its ✓ (.sheetConfirmButton, \
            Button(role: .confirm)); an alert's cancel is Button(L10n.tr("取消"), role: .cancel) {}. \
            New or repeated: \(found.filter { $0.value > 1 || Self.pending[$0.key] == nil }.keys.sorted()). \
            No longer there, drop from `pending`: \(Self.pending.filter { found[$0.key] == nil }.map { "\($0.key) (\($0.value))" }.sorted())
            """)
    }
}
