import SwiftUI

/// The Fintrack wordmark: "FINT₹ACK", with the rupee sign standing in for the R.
/// Drawn in code (not an image) so it stays sharp, takes any colour, and the
/// splash can animate each letter.
struct Wordmark: View {
    var size: CGFloat = 32
    var color: Color = Theme.textPrimary
    var rupeeColor: Color = Theme.accent

    var body: some View {
        HStack(spacing: size * Wordmark.tracking) {
            ForEach(Array(Wordmark.letters.enumerated()), id: \.offset) { i, ch in
                Wordmark.glyph(ch, size: size)
                    .foregroundStyle(i == Wordmark.rupeeIndex ? rupeeColor : color)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fintrack")
    }

    static let letters = Array("FINT₹ACK")
    static let rupeeIndex = 4
    static let tracking: CGFloat = 0.08

    static func glyph(_ ch: Character, size: CGFloat) -> Text {
        Text(String(ch))
            .font(.system(size: size, weight: .semibold).width(.expanded))
    }
}

/// The app icon in small, for About: the coin part way through its spin.
struct LogoTile: View {
    var size: CGFloat = 64
    var body: some View {
        Coin(angle: 36)
            .padding(size * 0.12)
            .frame(width: size, height: size)
            .background(Theme.surface)
            .overlay(Rectangle().strokeBorder(Theme.outline))
    }
}

#Preview {
    VStack(spacing: 30) {
        LogoTile(size: 160)
        Wordmark(size: 34)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.background)
}
