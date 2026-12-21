import SwiftUI

/// The Fintrack wordmark: "FINT₹ACK", with the rupee sign standing in for the R.
/// Drawn in code (not an image) so it stays sharp, takes any colour, and the
/// splash can animate each letter.
struct Wordmark: View {
    var size: CGFloat = 32
    var color: Color = Theme.textPrimary
    var rupeeColor: Color = Theme.textPrimary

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

/// The short mark: the wordmark's rupee sign. Used for the app icon,
/// small brand tiles and watermarks.
struct LogoMark: View {
    var color: Color = Theme.textPrimary

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            Text("₹")
                .font(.system(size: s * 0.62, weight: .semibold).width(.expanded))
                .foregroundStyle(color)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// App-icon style tile for small brand moments (About, empty states).
struct LogoTile: View {
    var size: CGFloat = 64
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: 0x2C2C2E), Color(hex: 0x050505)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08)))
            .overlay(LogoMark())
            .frame(width: size, height: size)
    }
}

#Preview {
    VStack(spacing: 30) {
        LogoTile(size: 160)
        Wordmark(size: 34)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black)
}
