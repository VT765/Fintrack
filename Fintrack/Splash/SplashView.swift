import SwiftUI

/// Animated launch, built from the FINT₹ACK wordmark ("Coin spin"): a coin is tossed up
/// to the centre while a rosette is engraved around it, and lands face on. It shrinks
/// into its own ₹, F I N T and A C K open out on both sides, and the tagline fades in.
/// No glow. A tap skips it. With Reduce Motion the finished word stands there from the
/// first frame, and only fades away.
struct SplashView: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var lit = false             // from the launch screen's black to the app's ground
    @State private var spin: Double = -720     // degrees around the coin's upright axis
    @State private var coinIn = false
    @State private var open = false            // letters out on both sides
    @State private var tagline = false
    @State private var finished = false

    @Namespace private var ns

    private var isOpen: Bool { open || reduceMotion }
    private var showsTagline: Bool { tagline || reduceMotion }

    private let size: CGFloat = 34
    private let letters = Wordmark.letters
    private let rupee = Wordmark.rupeeIndex

    var body: some View {
        ZStack {
            // What iOS shows before this is pure black; ease out of it.
            Theme.background.opacity(lit ? 1 : 0).background(.black).ignoresSafeArea()
                .animation(.easeOut(duration: 0.5), value: lit)

            VStack(spacing: 18) {
                ZStack {
                    word
                    // The coin sits at the centre. When the word opens it moves to the ₹'s
                    // slot (matched geometry, so nothing is measured) and turns into it.
                    if !isOpen {
                        Coin(angle: spin)
                            .frame(width: 112, height: 112)
                            .scaleEffect(coinIn ? 1 : 0.45)
                            .offset(y: coinIn ? 0 : 120)
                            .opacity(coinIn ? 1 : 0)
                            .matchedGeometryEffect(id: "rupee", in: ns, properties: .position)
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .background {
                    // Drawn around the coin, then it widens into the background as the word opens.
                    Engraving(color: Theme.accent.opacity(0.5), lineWidth: 0.8, delay: 0.05, duration: 1.05)
                        .frame(width: 264, height: 264)
                        .rotationEffect(.degrees(isOpen ? 20 : 0))
                        .scaleEffect(isOpen ? 1.7 : 1)
                        .opacity(isOpen ? 0.3 : 1)
                        .animation(.smooth(duration: 1.1), value: isOpen)
                }

                Text("Every rupee, on track.")
                    .caps(.caption, weight: .medium)
                    .foregroundStyle(Theme.textSecondary)
                    .opacity(showsTagline ? 1 : 0)
                    .offset(y: showsTagline ? 0 : 6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear { lit = true }
        .task { await run() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fintrack")
    }

    private var rupeeGlyph: some View {
        Wordmark.glyph(letters[rupee], size: size).foregroundStyle(Theme.accent)
    }

    private var word: some View {
        HStack(spacing: size * Wordmark.tracking) {
            ForEach(Array(letters.enumerated()), id: \.offset) { i, ch in
                if i == rupee {
                    // The ₹'s slot: empty (same width) until the coin lands in it.
                    if isOpen {
                        rupeeGlyph.matchedGeometryEffect(id: "rupee", in: ns, properties: .position)
                    } else {
                        rupeeGlyph.hidden()
                    }
                } else {
                    // Letters start tucked in towards the ₹ and slide out to their place.
                    let distance = CGFloat(i - rupee)
                    Wordmark.glyph(ch, size: size).foregroundStyle(Theme.textPrimary)
                        .opacity(isOpen ? 1 : 0)
                        .offset(x: isOpen ? 0 : -distance * size * 0.55)
                        .scaleEffect(isOpen ? 1 : 0.7)
                        .animation(.spring(response: 0.5, dampingFraction: 0.82)
                            .delay(0.03 * Double(abs(i - rupee) - 1)), value: isOpen)
                }
            }
        }
    }

    private func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func run() async {
        if reduceMotion {
            await wait(1.2)
            finish()
            return
        }

        await wait(0.15)
        withAnimation(.spring(response: 0.6, dampingFraction: 0.72)) { coinIn = true }
        withAnimation(.timingCurve(0.2, 0.7, 0.3, 1, duration: 1)) { spin = 0 }
        await wait(0.95)
        Haptics.soft()

        // F I N T and A C K open out on both sides; the word slides to centre.
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { open = true }
        await wait(0.45)
        withAnimation(.easeOut(duration: 0.45)) { tagline = true }

        await wait(0.75)
        finish()
    }

    /// Once only: the timer and a tap can both ask for it.
    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }
}

#Preview {
    SplashView {}
}
