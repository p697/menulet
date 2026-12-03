import SwiftUI

/// Keep a recognizable original name for cross-checking labels, without repeating an identical translation.
public struct OriginalName: View {
    private let localized: String
    private let original: String
    public init(_ localized: String, original: String) {
        self.localized = localized
        self.original = original
    }
    public var body: some View {
        if localized.localizedCaseInsensitiveCompare(original) != .orderedSame, !original.isEmpty {
            Text(verbatim: original)
        }
    }
}
