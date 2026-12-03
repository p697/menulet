import SwiftUI

/// Mutually exclusive settings on paper. Unlike CircleChoiceRow's optional filter, one choice always stays selected.
public struct InkChoicePicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let name: (Option) -> String

    public init(_ options: [Option], selection: Binding<Option>, name: @escaping (Option) -> String) {
        self.options = options; _selection = selection; self.name = name
    }

    public var body: some View {
        InkScroll(.horizontal) {
            HStack(spacing: 4) {
                ForEach(options, id: \.self) { option in
                    CircleChoice(name(option), selected: selection == option) { selection = option }
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
        }
        .accessibilityElement(children: .contain)
    }
}
