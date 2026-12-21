import SwiftUI

/// Animated launch, built from the FINT₹ACK wordmark:
/// "FINT" rises in letter by letter, the ₹ drops in like a coin and sends out
/// a ripple, "ACK" slides in after it, a line draws underneath, a light sweeps
/// across the word, then everything zooms through into the app.
struct SplashView: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var front = 0          // how many of F I N T are shown
    @State private var rupeeDrop: CGFloat = 1
    @State private var rupeeIn = false
    @State private var ripple = false
    @State private var back = 0           // how many of A C K are shown
    @State private var line: CGFloat = 0
    @State private var tagline = false
    @State private var shimmer: CGFloat = -1
    @State private var glow = false

    private let size: CGFloat = 34
    private let letters = Wordmark.letters
    private let rupee = Wordmark.rupeeIndex

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            // Soft white light behind the word
            RadialGradient(colors: [Color.white.opacity(0.10), .clear],
                           center: .center, startRadius: 10, endRadius: 300)
                .scaleEffect(glow ? 1.1 : 0.4)
                .opacity(glow ? 1 : 0)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    // Ripple from the ₹ landing
                    ForEach(0..<2, id: \.self) { i in
                        Circle()
                            .strokeBorder(Color.white.opacity(0.5), lineWidth: 1.5)
                            .frame(width: 36, height: 36)
                            .scaleEffect(ripple ? 4 + CGFloat(i) * 1.5 : 0.3)
                            .opacity(ripple ? 0 : (rupeeIn ? 0.8 : 0))
                            .offset(x: rupeeOffsetX)
                            .animation(.easeOut(duration: 1.1).delay(Double(i) * 0.15), value: ripple)
                    }

                    word
                        .overlay {
                            // A light sweep across the letters
                            LinearGradient(colors: [.clear, .white.opacity(0.7), .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: 70)
                                .rotationEffect(.degrees(20))
                                .offset(x: shimmer * 200)
                                .blendMode(.plusLighter)
                                .mask(Wordmark(size: size))
                        }
                }

                // Underline that draws out from the centre
                Capsule()
                    .fill(LinearGradient(colors: [.clear, Theme.textSecondary, .clear],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: 220 * line, height: 1.5)

                Text("Every rupee, on track.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .opacity(tagline ? 1 : 0)
                    .offset(y: tagline ? 0 : 8)
            }
        }
        .task { await run() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fintrack")
    }

    /// The word, with each letter driven by its own state.
    private var word: some View {
        HStack(spacing: size * Wordmark.tracking) {
            ForEach(Array(letters.enumerated()), id: \.offset) { i, ch in
                Wordmark.glyph(ch, size: size)
                    .foregroundStyle(Theme.textPrimary)
                    .modifier(LetterState(i: i, rupee: rupee, front: front, back: back,
                                          rupeeIn: rupeeIn, rupeeDrop: rupeeDrop))
            }
        }
    }

    /// Rough x of the ₹ relative to the word's centre, for the ripple.
    private var rupeeOffsetX: CGFloat { size * 0.35 }

    private func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func run() async {
        if reduceMotion {
            front = rupee; back = letters.count - rupee - 1; rupeeIn = true; rupeeDrop = 0; line = 1
            withAnimation(.easeIn(duration: 0.3)) { glow = true; tagline = true }
            await wait(1.0)
            onFinish()
            return
        }

        await wait(0.15)
        // F I N T rise in, one after another
        for n in 1...rupee {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { front = n }
            await wait(0.08)
        }
        await wait(0.12)

        // ₹ drops like a coin and bounces
        withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { rupeeIn = true; rupeeDrop = 0 }
        await wait(0.3)
        Haptics.soft()
        ripple = true
        withAnimation(.easeOut(duration: 0.9)) { glow = true }

        // A C K slide in after it
        for n in 1...(letters.count - rupee - 1) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { back = n }
            await wait(0.07)
        }
        withAnimation(.easeInOut(duration: 0.6)) { line = 1 }

        await wait(0.35)
        withAnimation(.easeOut(duration: 0.5)) { tagline = true }
        withAnimation(.easeInOut(duration: 0.9)) { shimmer = 1.2 }

        await wait(1.0)
        onFinish()
    }
}

/// Where each letter of the splash word is in its entrance.
private struct LetterState: ViewModifier {
    let i: Int
    let rupee: Int
    let front: Int
    let back: Int
    let rupeeIn: Bool
    let rupeeDrop: CGFloat

    func body(content: Content) -> some View {
        if i < rupee {
            let shown = i < front
            content
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 16)
                .blur(radius: shown ? 0 : 6)
        } else if i == rupee {
            content
                .opacity(rupeeIn ? 1 : 0)
                .offset(y: -90 * rupeeDrop)
                .scaleEffect(rupeeIn ? 1 : 0.6)
        } else {
            let shown = i - rupee - 1 < back
            content
                .opacity(shown ? 1 : 0)
                .offset(x: shown ? 0 : 24)
                .blur(radius: shown ? 0 : 6)
        }
    }
}

#Preview {
    SplashView {}
}
