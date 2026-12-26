import CoreText
import SwiftUI
import UIKit

/// The places where the big voice, Bagel Fat One, speaks. Everything else is SF Pro
/// through the system text styles.
enum BigStyle {
    /// "Protection is"
    case lead
    /// "Trackers"
    case name
    /// "What to block"
    case title
    /// "Blocked."
    case answer

    var size: CGFloat {
        switch self {
        case .lead: 29
        case .name: 25
        case .title: 46
        case .answer: 64
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .lead: .title
        case .name: .title2
        case .title, .answer: .largeTitle
        }
    }

    /// The font for `text`. A string that Bagel cannot draw completely is drawn whole in
    /// the rounded system font: two fonts in one word look broken.
    func font(for text: String) -> Font {
        BigFont.canDraw(text)
            ? .custom(BigFont.name, size: size, relativeTo: textStyle)
            : .system(textStyle, design: .rounded, weight: .black)
    }
}

enum BigFont {
    static let name = "BagelFatOne-Regular"
    static let tracking: CGFloat = -0.012

    /// The bundled subset covers Western European Latin only.
    private static let coverage = CTFontCopyCharacterSet(CTFontCreateWithName(name as CFString, 12, nil)) as CharacterSet

    static func canDraw(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { coverage.contains($0) || CharacterSet.whitespacesAndNewlines.contains($0) }
    }

    static func uiFont(for text: String, size: CGFloat) -> UIFont {
        if canDraw(text), let font = UIFont(name: name, size: size) { return font }
        let system = UIFont.systemFont(ofSize: size, weight: .black)
        return system.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? system
    }

    /// How wide the longest line of `text` is.
    static func width(of text: String, size: CGFloat) -> CGFloat {
        let font = uiFont(for: text, size: size)
        return NSAttributedString(string: text, attributes: [.font: font, .tracking: size * tracking]).size().width
    }
}

/// Text in the big voice: titles, names and answers.
struct BigText: View {
    private let text: String
    private let style: BigStyle

    init(_ text: LocalizedStringResource, _ style: BigStyle) {
        self.text = String(localized: text)
        self.style = style
    }

    init(verbatim text: String, _ style: BigStyle) {
        self.text = text
        self.style = style
    }

    var body: some View {
        Text(verbatim: text)
            .font(style.font(for: text))
            .tracking(style.size * BigFont.tracking)
            .tightLines(size: style.size)
            // Any larger, and "Dangerous" is wider than a small iPhone.
            .dynamicTypeSize(...(style == .title ? .accessibility2 : .accessibility5))
    }
}

extension View {
    /// Big text with its lines closer together than the font has them, which leaves room for
    /// stacked accents.
    func tightLines(_ factor: CGFloat = 1, size: CGFloat) -> some View {
        lineHeight(.multiple(factor: factor))
            .textRenderer(RoomForTails(room: size))
    }
}

/// Draws text as it is, only with room around its lines. iOS 26 cuts off whatever reaches out
/// of a line that is lower than the font wants: the tail of a g, and the whole foot of a
/// second line.
private struct RoomForTails: TextRenderer {
    let room: CGFloat

    var displayPadding: EdgeInsets { EdgeInsets(top: room, leading: room, bottom: room, trailing: room) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
}

/// One giant word or price on one line, as large as fits.
///
/// Its frame is the ink of the letters, not the line height: "on." has nothing above the
/// x-height and "paused." has a descender, and with the font's own line height the space
/// around the word would be different for each.
struct GiantWord: View {
    private let text: String
    private let size: CGFloat
    private let width: CGFloat?
    private let height: CGFloat?
    private let endsAtBaseline: Bool

    @ScaledMetric(relativeTo: .largeTitle) private var scale = 1.0
    @State private var measuredWidth: CGFloat?

    /// `width` is the room there is. Left out, the word measures its container. `height`
    /// limits the ink from top to bottom.
    /// `endsAtBaseline` ignores descenders, for a line that others are spaced from.
    init(_ text: String, size: CGFloat = 172, width: CGFloat? = nil, height: CGFloat? = nil, endsAtBaseline: Bool = false) {
        self.text = text
        self.size = size
        self.width = width
        self.height = height
        self.endsAtBaseline = endsAtBaseline
    }

    var body: some View {
        let ink = Ink(text, size: size * scale, room: CGSize(width: width ?? measuredWidth ?? 262, height: height ?? .infinity))
        let bottom = endsAtBaseline ? 0 : ink.bottom
        Text(verbatim: text)
            .font(Font(ink.font))
            .tracking(ink.font.pointSize * BigFont.tracking)
            .lineLimit(1)
            .fixedSize()
            .alignmentGuide(.leading) { $0[.leading] + ink.left }
            .alignmentGuide(.top) { $0[.firstTextBaseline] - ink.top }
            .frame(width: ink.width, height: ink.top - bottom, alignment: .topLeading)
            // With a minimum it can also get narrower again, when a window does.
            .frame(minWidth: width == nil ? 0 : nil, maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { newWidth in
                if width == nil { measuredWidth = newWidth }
            }
    }

    /// Whether letters go below the baseline, which needs a smaller gap under the word.
    static func hasDescender(_ text: String) -> Bool { text.contains { "gjpqy".contains($0) } }

    private struct Ink {
        var font: UIFont
        /// From the baseline up, except `left`, which is from the start of the line.
        var left: CGFloat, width: CGFloat, top: CGFloat, bottom: CGFloat

        init(_ text: String, size: CGFloat, room: CGSize) {
            func bounds(_ font: UIFont) -> CGRect {
                let line = CTLineCreateWithAttributedString(NSAttributedString(
                    string: text,
                    // As drawn: with `.kern` the font would join the ff of "off." and
                    // come out narrower.
                    attributes: [.font: font, .tracking: font.pointSize * BigFont.tracking]
                ))
                return CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            }
            let full = BigFont.uiFont(for: text, size: size)
            let natural = bounds(full)
            let scale = min(room.width / max(natural.width, 1), room.height / max(natural.height, 1))
            guard scale < 1, natural.width > 0 else {
                (font, left, width, top, bottom) = (full, natural.minX, natural.width, natural.maxY, natural.minY)
                return
            }
            let fitted = BigFont.uiFont(for: text, size: size * max(scale, 0.1))
            let box = bounds(fitted)
            (font, left, width, top, bottom) = (fitted, box.minX, box.width, box.maxY, box.minY)
        }
    }
}
