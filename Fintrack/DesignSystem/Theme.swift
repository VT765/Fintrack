import SwiftUI

/// Every colour, size and motion value in the app. Screens never hard-code these.
/// The raw numbers are in `Palette`; here they get their meaning.
///
/// Four rules hold the look together:
/// - Black, white and grey. Colour only ever says something: red removes, blue edits,
///   green is money coming in, orange needs attention. Charts have colours of their own.
/// - Boxes are square. Only people (avatars), rings and coins are round.
/// - Something raised (a `Block`) is chosen or can be pressed: white for the chosen
///   option and a page's main action, black for keys and small actions. Everything else
///   is flat with a hairline edge.
/// - Page titles and big amounts are serif, small labels are spaced capitals.
enum Theme {
    // MARK: Ground (dark only)
    static let background = Color(hex: Palette.background)
    static let surface = Color(hex: Palette.surface)
    static let elevated = Color(hex: Palette.elevated)
    static let raised = Color(hex: Palette.raised)
    /// Hairlines: between rows, and round boxes that only hold something.
    static let separator = Color.white.opacity(0.11)
    /// The edge of a flat box that can be tapped.
    static let outline = Color.white.opacity(0.22)

    // MARK: Text on the ground. For text on a fill, use that fill's `Tone.label`.
    static let textPrimary = Color(hex: Palette.text)
    static let textSecondary = Color(hex: Palette.textSecondary)
    static let textTertiary = Color(hex: Palette.textTertiary)

    /// Something to tap, or chosen, that isn't a block.
    static let accent = textPrimary

    // MARK: Colour, only where it says something
    /// Money coming in.
    static let credit = Color(hex: Palette.green)
    /// Needs a look: money I owe, a balance below zero, a possible duplicate.
    static let attention = Color(hex: Palette.orange)
    /// Removes something, or something is wrong.
    static let danger = Color(hex: Palette.red)
    /// Changes something that is already saved.
    static let edit = Color(hex: Palette.blue)

    static let calendarTint = Color(hex: Palette.calendar)

    /// Fills for swipe buttons. The system writes their labels in white, so these
    /// are deep enough for white text; the bright colours are not.
    enum Swipe {
        /// Delete and archive.
        static let remove = Color(hex: Palette.deepRed)
        static let edit = Color(hex: Palette.deepBlue)
        /// Pin and restore.
        static let plain = Color(hex: Palette.quiet)
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    /// How far a block stands out from the page.
    static let depth: CGFloat = 3

    enum Motion {
        static let spring = Animation.spring(response: 0.35, dampingFraction: 0.8)
        static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.85)
        static let bouncy = Animation.spring(response: 0.45, dampingFraction: 0.6)
        /// The chosen block moving along its track: one even glide, no bounce.
        static let glide = Animation.smooth(duration: 0.32)
        /// Bars, rings and charts growing to their value.
        static let grow = Animation.smooth(duration: 0.75)
        /// A block going down under the finger, and coming back up.
        static let press = Animation.easeOut(duration: 0.06)
        static let release = Animation.spring(response: 0.28, dampingFraction: 0.55)
        /// What movement becomes when Reduce Motion is on: a short fade.
        static let fade = Animation.easeInOut(duration: 0.18)
        /// For a part that takes the place of another: the old one leaves at once, the new
        /// one comes when the others have made room, so the two are never seen together.
        static let swap = AnyTransition.asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.13)),
            removal: .opacity.animation(.easeOut(duration: 0.07)))
    }

    enum Font {
        /// Amounts in rows and boxes.
        static func amount(_ size: CGFloat, weight: SwiftUI.Font.Weight = .semibold) -> SwiftUI.Font {
            .system(size: size, weight: weight)
        }

        /// The one big amount of a screen.
        static func hero(_ size: CGFloat) -> SwiftUI.Font {
            .system(size: size, weight: .bold, design: .serif)
        }

        static func title(_ style: SwiftUI.Font.TextStyle) -> SwiftUI.Font {
            .system(style, design: .serif, weight: .bold)
        }
    }

    /// Navigation titles in the app's serif. Called once at launch.
    static func styleNavigationTitles() {
        func serif(_ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
            let system = UIFont.systemFont(ofSize: size, weight: .bold)
            let font = system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
            return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
        }
        let bar = UINavigationBar.appearance()
        let color = UIColor(textPrimary)
        bar.largeTitleTextAttributes = [.font: serif(34, .largeTitle), .foregroundColor: color]
        bar.titleTextAttributes = [.font: serif(18, .headline), .foregroundColor: color]
    }
}

extension View {
    /// Small labels in spaced capitals.
    func caps(_ style: Font.TextStyle = .caption2, weight: Font.Weight = .semibold) -> some View {
        font(.system(style, weight: weight)).tracking(1.3).textCase(.uppercase)
    }

    /// For words in a box of a fixed size. They follow the user's text size until the box
    /// is full; any larger and they would be cut off.
    func fitsBox(_ largest: DynamicTypeSize = .xxLarge) -> some View { dynamicTypeSize(...largest) }

    /// For a name in a row: one line, or two at the accessibility text sizes.
    func nameLines() -> some View { modifier(NameLines()) }
}

private struct NameLines: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize
    func body(content: Content) -> some View { content.lineLimit(typeSize.isAccessibilitySize ? 2 : 1) }
}

/// A flat colour, the text colour that can be read on it, and the two shades its
/// sides take when it is a `Block`. Everything filled takes a Tone, so a label can
/// never end up the same colour as what is behind it.
struct Tone: Equatable {
    let color: Color
    let label: Color
    let right: Color
    let bottom: Color

    init(_ fill: RGB) {
        color = Color(fill)
        label = Color(fill.readableLabel)
        right = Color(fill.shaded(0.7))
        bottom = Color(fill.shaded(0.48))
    }

    init(_ hex: Int) { self.init(RGB(hex)) }

    private init(color: Int, label: Int, right: Int, bottom: Int) {
        self.color = Color(hex: color)
        self.label = Color(hex: label)
        self.right = Color(hex: right)
        self.bottom = Color(hex: bottom)
    }

    /// The tone as a faint tile behind an icon or a word in the same tone.
    var tile: Color { color.opacity(0.15) }
}

extension Tone {
    /// White: the chosen option, and the main action of a page.
    static let main = Tone(Palette.text)
    /// Black, with its sides catching the light: number keys and small actions in a row.
    static let key = Tone(color: Palette.keyFace, label: Palette.text, right: Palette.keyRight, bottom: Palette.keyBottom)
    /// Grey icons on their tile, and chart marks that need no colour.
    static let neutral = Tone(Palette.textSecondary)
    /// A darker grey: the middle part of a bar, and a switch that is off.
    static let quiet = Tone(Palette.quiet)

    static let credit = Tone(Palette.green)
    static let attention = Tone(Palette.orange)
    static let danger = Tone(Palette.red)

    /// A category in a chart; everywhere else categories are grey. The colour is the
    /// user's own data: this keeps its hue and makes it readable.
    static func category(_ hex: Int) -> Tone { Tone(RGB(Palette.distinctCategory(hex)).brightened) }
}

extension Color {
    init(_ rgb: RGB, opacity: Double = 1) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: opacity)
    }

    init(hex: Int, opacity: Double = 1) { self.init(RGB(hex), opacity: opacity) }
}

extension ShareMode {
    /// Short label for a person's share.
    var title: String {
        switch self {
        case .mine: "Mine"
        case .paysBack: "Pays back"
        case .treat: "My treat"
        }
    }

    var symbol: String {
        switch self {
        case .mine: "person.fill"
        case .paysBack: "arrow.uturn.backward"
        case .treat: "gift.fill"
        }
    }
}

extension EntryKind {
    var title: String {
        switch self {
        case .debit: "Debit"
        case .credit: "Credit"
        case .transfer: "Transfer"
        case .writeOff: "Write-off"
        }
    }

    var symbol: String {
        switch self {
        case .debit: "arrow.up.right"
        case .credit: "arrow.down.left"
        case .transfer: "arrow.left.arrow.right"
        case .writeOff: "checkmark.seal.fill"
        }
    }
}
