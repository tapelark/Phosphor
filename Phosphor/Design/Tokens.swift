import SwiftUI

// Colours are asset catalog colours in Assets.xcassets/Colors, each with its light, dark
// and Increase Contrast values. Xcode generates a name for each, so views write
// `.foregroundStyle(.text2)` or `Color.groundOn`. `accent` is the catalog's AccentColor.
// The hex values live only there.

/// Distances between things.
enum Space {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 48

    /// Screen edge for text.
    static let textEdge: CGFloat = 24
    /// Screen edge for buttons and fields, so that they line up with the system tab bar.
    static let buttonEdge: CGFloat = 21
}

/// Corner radii. Buttons and switches are capsules.
enum Corner {
    static let field: CGFloat = 26
    static let planRow: CGFloat = 22
    static let group: CGFloat = 26
    static let panel: CGFloat = 38
}

enum ControlHeight {
    static let button: CGFloat = 56
    static let field: CGFloat = 52
    static let row: CGFloat = 48
}
