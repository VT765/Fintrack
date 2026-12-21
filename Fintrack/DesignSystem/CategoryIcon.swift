import SwiftUI

/// A category icon on its own (no tile): a line symbol in `tint`, or an emoji.
struct CategoryGlyph: View {
    let icon: String
    var tint: Color
    var size: CGFloat

    var body: some View {
        if CategoryIcon.isSymbol(icon) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(tint)
        } else {
            Text(icon.isEmpty ? "•" : icon).font(.system(size: size))
        }
    }
}

/// An icon and a name in one line, for lists, menus and the Insights caption.
struct CategoryLabel: View {
    let icon: String
    let name: String
    var tint: Color = Theme.textSecondary

    var body: some View {
        HStack(spacing: 6) {
            CategoryGlyph(icon: icon, tint: tint, size: 13)
            Text(name)
        }
    }
}

extension Theme {
    /// A category's colour for its icon: brighter than the muted chart colour, so
    /// the symbols are easy to tell apart on black.
    static func categoryIcon(_ hex: Int, opacity: Double = 1) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        let gray = 0.299 * r + 0.587 * g + 0.114 * b
        func soften(_ c: Double) -> Double { c * 0.8 + gray * 0.2 }
        return Color(.sRGB, red: soften(r), green: soften(g), blue: soften(b), opacity: opacity)
    }
}

extension Category {
    /// The symbol name when the icon is one, for `Label(_:systemImage:)` in menus.
    @MainActor var symbolName: String? { CategoryIcon.isSymbol(icon) ? icon : nil }
}
