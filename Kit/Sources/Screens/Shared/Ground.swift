import SwiftUI

extension VerticalAlignment {
    private enum Ground: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d[.bottom] }
    }

    /// The line drawings stand on, so bottles and glasses of different heights share a floor: the shelf under a bottle,
    /// or a menu line's essentials, which its little glass stands on.
    static let ground = VerticalAlignment(Ground.self)
}
