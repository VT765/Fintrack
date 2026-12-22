import SwiftUI

// Fine line work, drawn in code: rosettes like the ones engraved on rupee notes, and
// the dial behind the amount on the Add screen. Used where money is the whole point
// of the view; everywhere else stays plain.

/// A rosette made of one continuous line that goes round `turns` times while
/// swinging in and out `lobes` times. Because it is one line, `trim` draws it the
/// way a pen would. `lobes` and `turns` must share no factor, or the line closes early.
nonisolated struct Rosette: Shape {
    var lobes = 37
    var turns = 4
    /// How far the petals reach in, as a share of the radius.
    var depth: CGFloat = 0.42

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let steps = lobes * 16
        func point(_ i: Int) -> CGPoint {
            let t = Double(i) / Double(steps) * 2 * .pi
            let swing = CGFloat(cos(t * Double(lobes)))
            let r = radius * (1 - depth / 2 + depth / 2 * swing)
            let angle = t * Double(turns)
            return CGPoint(x: rect.midX + r * CGFloat(cos(angle)), y: rect.midY + r * CGFloat(sin(angle)))
        }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }

        // Curves through the middles of the steps, so a large rosette shows no corners.
        var path = Path()
        path.move(to: middle(point(0), point(1)))
        for i in 1...steps { path.addQuadCurve(to: middle(point(i), point(i + 1)), control: point(i)) }
        return path
    }
}

/// Two rosettes, one inside the other. They draw themselves the first time they
/// appear; with Reduce Motion they are simply there.
struct Engraving: View {
    var color: Color
    var lineWidth: CGFloat = 0.8
    var delay = 0.1
    var duration = 1.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        let end: CGFloat = drawn || reduceMotion ? 1 : 0
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                Rosette(lobes: 41, turns: 5, depth: 0.36)
                    .trim(from: 0, to: end)
                    .stroke(color, lineWidth: lineWidth)
                Rosette(lobes: 23, turns: 4, depth: 0.5)
                    .trim(from: 0, to: end)
                    .stroke(color, lineWidth: lineWidth)
                    .padding(size * 0.2)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear {
            guard !drawn else { return }
            withAnimation(.easeInOut(duration: duration).delay(delay)) { drawn = true }
        }
        .accessibilityHidden(true)
    }
}

/// A raised card with a rosette engraved in the trailing corner, thinning out before it
/// reaches the numbers.
struct HeroCard<Content: View>: View {
    let tone: Tone
    /// Diameter of the rosette.
    var rosette: CGFloat = 190
    @ViewBuilder var content: Content

    var body: some View {
        content
            .foregroundStyle(tone.label)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.trailing, .bottom], Theme.depth)
            .background {
                Block(tone: tone)
                    .overlay {
                        Engraving(color: tone.label.opacity(0.34))
                            .frame(width: rosette, height: rosette)
                            .mask {
                                LinearGradient(stops: [.init(color: .clear, location: 0.06), .init(color: .black, location: 0.62)],
                                               startPoint: .leading, endPoint: .trailing)
                            }
                            .offset(x: rosette * 0.36)
                            // The minimums let the frame be smaller than the rosette, so that
                            // it is cut off at the edges of the card.
                            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .trailing)
                            .clipped()
                            .padding([.trailing, .bottom], Theme.depth)
                    }
            }
    }
}

/// The dial behind the amount on the Add screen, like the one on a safe. It turns one
/// tick with every key, and sends a bright ring outwards when something is saved.
struct AmountDial: View {
    /// How far it is turned, in ticks.
    let turn: Int
    /// Each time this goes up, a ring runs outwards.
    let pulse: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let ticks = 72
    private static let radius: CGFloat = 138

    private struct Wave { var scale = 1.0, opacity = 0.0 }

    var body: some View {
        ZStack {
            // The dial: a ring of ticks between two hairlines.
            Ticks(count: Self.ticks)
                .stroke(Theme.textPrimary.opacity(0.5), lineWidth: 1)
                .frame(width: Self.radius * 2, height: Self.radius * 2)
                .rotationEffect(.degrees(reduceMotion ? 0 : Double(turn) * 360 / Double(Self.ticks)))
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: turn)
            ForEach(0..<6, id: \.self) { i in
                Circle().stroke(Theme.textPrimary.opacity(0.32 * pow(0.66, Double(i))), lineWidth: 1)
                    .frame(width: diameter(i), height: diameter(i))
            }
            ForEach(0..<2, id: \.self) { i in
                Circle().stroke(Theme.textPrimary, lineWidth: 2)
                    .frame(width: Self.radius * 1.3, height: Self.radius * 1.3)
                    .keyframeAnimator(initialValue: Wave(), trigger: reduceMotion ? 0 : pulse) { ring, wave in
                        ring.scaleEffect(wave.scale).opacity(wave.opacity)
                    } keyframes: { _ in
                        let late = Double(i) * 0.12
                        KeyframeTrack(\.scale) {
                            LinearKeyframe(1, duration: 0.01 + late)
                            CubicKeyframe(2.6, duration: 0.7)
                            MoveKeyframe(1)
                        }
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(0, duration: 0.01 + late)
                            LinearKeyframe(0.9, duration: 0.06)
                            LinearKeyframe(0, duration: 0.64)
                        }
                    }
            }
        }
        // Level with the amount and gone before the controls above and below it.
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: .black, location: 0.42),
                                   .init(color: .black, location: 0.58), .init(color: .clear, location: 0.8)],
                           startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func diameter(_ i: Int) -> CGFloat {
        (i == 0 ? Self.radius - 9 : Self.radius + CGFloat(i - 1) * CGFloat(i + 13)) * 2
    }

    /// Short lines pointing at the middle, every sixth one longer.
    private nonisolated struct Ticks: Shape {
        let count: Int
        func path(in r: CGRect) -> Path {
            var p = Path()
            let outer = min(r.width, r.height) / 2
            for i in 0..<count {
                let a = Double(i) / Double(count) * 2 * .pi, inner = outer - (i % 6 == 0 ? 9 : 5)
                p.move(to: CGPoint(x: r.midX + outer * CGFloat(cos(a)), y: r.midY + outer * CGFloat(sin(a))))
                p.addLine(to: CGPoint(x: r.midX + inner * CGFloat(cos(a)), y: r.midY + inner * CGFloat(sin(a))))
            }
            return p
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        HeroCard(tone: .main) { Text("₹4,18,671").font(Theme.Font.hero(36)).padding(24) }
        Text("₹1,200").font(Theme.Font.hero(60)).background { AmountDial(turn: 0, pulse: 0) }.frame(height: 300)
    }
    .padding()
    .frame(maxHeight: .infinity)
    .background(Theme.background)
}
