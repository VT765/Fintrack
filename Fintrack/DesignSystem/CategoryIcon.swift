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

extension Category {
    /// The symbol name when the icon is one, for `Label(_:systemImage:)` in menus.
    @MainActor var symbolName: String? { CategoryIcon.isSymbol(icon) ? icon : nil }
}
