import SwiftUI

// Raised controls. A block is a solid tile seen from its upper left: a flat face, a
// lit right side and a darker bottom side. Under the finger the face sinks onto its
// sides, so a press looks and feels like a real key.

/// One of the two visible sides of a block, drawn inside the block's whole frame.
nonisolated struct BlockSide: Shape {
    enum Side { case right, bottom }

    let side: Side
    var depth: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        let corner = CGPoint(x: r.maxX - depth, y: r.maxY - depth)
        switch side {
        case .right:
            p.move(to: CGPoint(x: r.maxX - depth, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + depth))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        case .bottom:
            p.move(to: CGPoint(x: r.minX, y: r.maxY - depth))
            p.addLine(to: CGPoint(x: r.minX + depth, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        }
        p.addLine(to: corner)
        p.closeSubpath()
        return p
    }
}

/// The block itself, for use as a background. Its face is `depth` smaller than its
/// frame on the right and at the bottom; that is where the sides are.
struct Block: View {
    let tone: Tone
    var down = false
    var depth: CGFloat = Theme.depth

    var body: some View {
        ZStack {
            BlockSide(side: .right, depth: depth).fill(tone.right)
            BlockSide(side: .bottom, depth: depth).fill(tone.bottom)
            tone.color
                .padding([.trailing, .bottom], depth)
                .offset(x: down ? depth : 0, y: down ? depth : 0)
        }
    }
}

/// A button that is a block. What it shows sits on the face and moves with it. When
/// it can't be used it lies flat and grey, with its label still readable.
struct BlockStyle: ButtonStyle {
    var tone: Tone = .main
    var depth: CGFloat = Theme.depth
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed && enabled
        configuration.label
            .foregroundStyle(enabled ? tone.label : Theme.textTertiary)
            .offset(x: down ? depth : 0, y: down ? depth : 0)
            .padding([.trailing, .bottom], depth)
            .background {
                if enabled { Block(tone: tone, down: down, depth: depth) } else { Theme.elevated }
            }
            .contentShape(Rectangle())
            .animation(down ? Theme.Motion.press : Theme.Motion.release, value: down)
            .animation(Theme.Motion.snappy, value: enabled)
    }
}

/// The main action of a screen or sheet: a wide white block.
struct MainButton: View {
    let title: String
    /// Something to know before pressing, at the trailing end in place of the arrow.
    var detail: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) { MainLabel(title: title, detail: detail) }
            .buttonStyle(BlockStyle())
    }
}

/// What a main action looks like, for a `NavigationLink` too: `.buttonStyle(BlockStyle())`.
struct MainLabel: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            Text(title).font(.headline).contentTransition(.numericText())
            if let detail {
                Spacer()
                Text(detail).font(.subheadline.weight(.semibold))
            } else {
                LongArrow().stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .square, lineJoin: .miter)).frame(width: 24, height: 9)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .frame(height: 51)
        .fitsBox(.xxxLarge)
    }
}

/// A quieter action: a wide flat box with an outline.
struct OutlineStyle: ButtonStyle {
    var tint: Color = Theme.textPrimary
    var height: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .fitsBox()
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(configuration.isPressed ? Theme.raised : .clear)
            .overlay(Rectangle().strokeBorder(Theme.outline))
            .contentShape(Rectangle())
            .animation(Theme.Motion.fade, value: configuration.isPressed)
    }
}

/// A long, thin arrow to the right.
nonisolated struct LongArrow: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.move(to: CGPoint(x: r.maxX - r.height / 2, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.maxX - r.height / 2, y: r.maxY))
        return p
    }
}

/// Two slanted strips that pass over a white block once, each time `trigger` goes up,
/// like light over metal. They are a soft grey, because white would not show on white.
struct Shimmer: View {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height, reach = geo.size.width + height
            HStack(spacing: 7) {
                Rectangle().frame(width: 12)
                Rectangle().frame(width: 22)
            }
            .foregroundStyle(Color(hex: Palette.ink, opacity: 0.13))
            .frame(height: height * 1.6)
            .rotationEffect(.degrees(28))
            .keyframeAnimator(initialValue: -60.0, trigger: reduceMotion ? 0 : trigger) { strips, x in
                strips.offset(x: x, y: -height * 0.3).opacity(x > -60 && x < reach ? 1 : 0)
            } keyframes: { _ in
                KeyframeTrack { MoveKeyframe(-60); CubicKeyframe(reach, duration: 0.7); MoveKeyframe(-60) }
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview {
    VStack(spacing: 24) {
        MainButton(title: "Settle up") {}
        MainButton(title: "Save") {}.disabled(true)
        Button { } label: { Text("7").font(.title2).frame(width: 90, height: 51) }.buttonStyle(BlockStyle(tone: .key))
    }
    .padding()
    .frame(maxHeight: .infinity)
    .background(Theme.background)
}
