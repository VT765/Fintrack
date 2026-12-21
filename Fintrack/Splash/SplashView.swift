import SwiftUI

/// Animated launch, built from the FINT₹ACK wordmark ("Coin spin"):
/// the ₹ spins in alone at the centre like a coin, lands, then F I N T and
/// A C K open out on both sides of it and the tagline fades in. No glow.
struct SplashView: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var spin: Double = 0        // degrees around the vertical axis
    @State private var coinIn = false
    @State private var open = false            // letters out on both sides
    @State private var tagline = false

    @Namespace private var ns

    private let size: CGFloat = 34
    private let letters = Wordmark.letters
    private let rupee = Wordmark.rupeeIndex

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    word
                    // The lone coin sits at the centre; when the word opens it
                    // moves into its slot (matched geometry), so nothing is measured.
                    if !open {
                        rupeeGlyph
                            .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                            .scaleEffect(coinIn ? 1 : 1.7)
                            .opacity(coinIn ? 1 : 0)
                            .matchedGeometryEffect(id: "rupee", in: ns)
                    }
                }

                Text("Every rupee, on track.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .opacity(tagline ? 1 : 0)
                    .offset(y: tagline ? 0 : 6)
            }
        }
        .task { await run() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fintrack")
    }

    private var rupeeGlyph: some View {
        Wordmark.glyph(letters[rupee], size: size).foregroundStyle(Theme.textPrimary)
    }

    private var word: some View {
        HStack(spacing: size * Wordmark.tracking) {
            ForEach(Array(letters.enumerated()), id: \.offset) { i, ch in
                if i == rupee {
                    // The ₹'s slot: empty (same width) until the coin lands in it.
                    if open {
                        rupeeGlyph.matchedGeometryEffect(id: "rupee", in: ns)
                    } else {
                        rupeeGlyph.hidden()
                    }
                } else {
                    // Letters start tucked in towards the ₹ and slide out to their place.
                    let distance = CGFloat(i - rupee)
                    Wordmark.glyph(ch, size: size).foregroundStyle(Theme.textPrimary)
                        .opacity(open ? 1 : 0)
                        .offset(x: open ? 0 : -distance * size * 0.55)
                        .scaleEffect(open ? 1 : 0.7)
                        .animation(.spring(response: 0.5, dampingFraction: 0.82)
                            .delay(0.03 * Double(abs(i - rupee) - 1)), value: open)
                }
            }
        }
    }

    private func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func run() async {
        if reduceMotion {
            coinIn = true; open = true
            withAnimation(.easeIn(duration: 0.3)) { tagline = true }
            await wait(1.0)
            onFinish()
            return
        }

        await wait(0.15)
        // The ₹ spins in like a tossed coin and settles face on.
        withAnimation(.easeOut(duration: 0.25)) { coinIn = true }
        withAnimation(.timingCurve(0.2, 0.7, 0.3, 1, duration: 0.9)) { spin = 720 }
        await wait(0.85)
        Haptics.soft()

        // F I N T and A C K open out on both sides; the word slides to centre.
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { open = true }
        await wait(0.45)
        withAnimation(.easeOut(duration: 0.45)) { tagline = true }

        await wait(1.0)
        onFinish()
    }
}

#Preview {
    SplashView {}
}
