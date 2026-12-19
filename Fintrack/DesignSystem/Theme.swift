import SwiftUI

/// Every colour, size and motion value in the app. Screens never hard-code
/// these: change a token here and every screen follows.
enum Theme {
    // MARK: Surfaces (dark only)

    static let background = Color(hex: 0x000000)
    static let surface = Color(hex: 0x1C1C1E)
    static let elevated = Color(hex: 0x2C2C2E)
    static let separator = Color(hex: 0x38383A)

    // MARK: Text

    static let textPrimary = Color.white
    static let textSecondary = Color(hex: 0x8E8E93)
    static let textTertiary = Color(hex: 0x636366)

    // MARK: Accents

    static let blue = Color(hex: 0x0A84FF)
    static let cream = Color(hex: 0xF2E8D5)
    static let orange = Color(hex: 0xFF9F0A)
    static let green = Color(hex: 0x30D158)
    static let red = Color(hex: 0xFF453A)

    /// Money coming in.
    static let credit = green
    /// Destructive actions.
    static let destructive = red

    // MARK: Spacing

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    // MARK: Corner radius

    enum Radius {
        static let small: CGFloat = 14
        static let medium: CGFloat = 20
        static let large: CGFloat = 28
    }

    // MARK: Motion

    enum Motion {
        /// The default spring for taps, chips and cards.
        static let spring = Animation.spring(response: 0.35, dampingFraction: 0.8)
        /// Quicker spring for small feedback such as key presses.
        static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.85)
    }
}

extension Color {
    /// `Color(hex: 0x0A84FF)`, opaque sRGB.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
