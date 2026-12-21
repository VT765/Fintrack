import SwiftUI

/// Every colour, size and motion value in the app. Screens never hard-code these.
enum Theme {
    // MARK: Surfaces (dark only)
    static let background = Color(hex: 0x000000)
    static let surface = Color(hex: 0x141416)
    static let elevated = Color(hex: 0x232326)
    static let raised = Color(hex: 0x2E2E32)
    static let separator = Color.white.opacity(0.08)

    // MARK: Text
    static let textPrimary = Color.white
    static let textSecondary = Color(hex: 0x8E8E93)
    static let textTertiary = Color(hex: 0x5C5C61)

    // MARK: Brand: monochrome (black, white, grey)
    /// Main accent: selected chips, Save for Me, links, tint.
    static let accent = Color(hex: 0xF2F2F2)
    /// Darker end of the brand gradient.
    static let accentDeep = Color(hex: 0x8E8E93)
    static let coin = Color.white
    static let brandGradient = LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xA1A1A6)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing)

    // MARK: Supporting tones. Only green and red carry colour; the rest are greys.
    static let blue = Color(hex: 0xA1A1A6)      // grey: transfer, company
    static let lilac = Color(hex: 0xC7C7CC)     // light grey: person (family)
    static let orange = Color(hex: 0x8E8E93)    // mid grey: lent, split, "you owe"
    static let green = Color(hex: 0x6DB892)     // sage: credit, income, "you'll receive"
    static let red = Color(hex: 0xD9685B)       // brick: delete, errors, negative

    /// Category colours are user data (often bright). Draw them close to grey,
    /// keeping only a hint of the hue so charts stay readable.
    static func category(_ hex: Int, opacity: Double = 1) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        let gray = 0.299 * r + 0.587 * g + 0.114 * b
        func mute(_ c: Double) -> Double { (c * 0.22 + gray * 0.78) * 0.95 }
        return Color(.sRGB, red: mute(r), green: mute(g), blue: mute(b), opacity: opacity)
    }

    static let credit = green
    static let transfer = blue
    static let destructive = red

    static func color(for kind: EntryKind) -> Color {
        switch kind {
        case .debit: textPrimary
        case .credit: credit
        case .transfer: transfer
        }
    }

    /// Each "For" has its own colour so a wrong pick is obvious at a glance.
    static func color(for f: ForWhom) -> Color {
        switch f {
        case .me: .white
        case .person: lilac
        case .company: blue
        case .lent, .split: orange
        }
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let small: CGFloat = 14
        static let medium: CGFloat = 20
        static let large: CGFloat = 28
    }

    enum Motion {
        static let spring = Animation.spring(response: 0.35, dampingFraction: 0.8)
        static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.85)
        static let bouncy = Animation.spring(response: 0.45, dampingFraction: 0.6)
    }

    enum Font {
        static func amount(_ size: CGFloat, weight: SwiftUI.Font.Weight = .semibold) -> SwiftUI.Font {
            .system(size: size, weight: weight, design: .rounded)
        }
    }
}

extension Color {
    init(hex: Int, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension ForWhom {
    var title: String {
        switch self {
        case .me: "Me"
        case .person: "Person"
        case .company: "Company"
        case .lent: "Lent"
        case .split: "Split"
        }
    }

    var symbol: String {
        switch self {
        case .me: "person.fill"
        case .person: "heart.fill"
        case .company: "briefcase.fill"
        case .lent: "arrow.uturn.right"
        case .split: "person.3.fill"
        }
    }

    var personKind: PersonKind? {
        switch self {
        case .me: nil
        case .company: .company
        case .person, .lent, .split: .person
        }
    }
}

extension EntryKind {
    var title: String {
        switch self {
        case .debit: "Debit"
        case .credit: "Credit"
        case .transfer: "Transfer"
        }
    }
}
