import SwiftUI

// Every "choose one of these" control in the app. The options lie flat; the chosen one
// stands up as a white block and slides to wherever the choice goes.

/// Draws `labels` twice, resting and in the black that goes on the block, and lets the
/// block's face mask the second copy. Wherever the block is during a slide, the text on
/// it is readable and the text beside it is not disturbed.
struct BlockReveal<Labels: View>: View {
    /// Where the block's face is, in this view's space. Its sides stick out past it.
    let face: CGRect
    @ViewBuilder var labels: (_ onBlock: Bool) -> Labels

    var body: some View {
        ZStack(alignment: .topLeading) {
            labels(false)
            Block(tone: .main)
                .frame(width: max(face.width, 0) + Theme.depth, height: max(face.height, 0) + Theme.depth)
                .offset(x: face.minX, y: face.minY)
                .opacity(face.isEmpty ? 0 : 1)
                .allowsHitTesting(false)
            labels(true)
                .foregroundStyle(Tone.main.label)
                .mask(alignment: .topLeading) {
                    Rectangle()
                        .frame(width: max(face.width, 0), height: max(face.height, 0))
                        .offset(x: face.minX, y: face.minY)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Debit / Credit / Transfer

/// The kind of entry. The chosen kind opens up with its name; the other two rest
/// as arrows. Tap one, or slide a finger across.
struct KindSwitcher: View {
    @Binding var kind: EntryKind

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let kinds = EntryKind.userKinds
    /// How much wider the chosen segment is than a resting one.
    private let openWidth: CGFloat = 2.6
    private let inset: CGFloat = 3
    static let height: CGFloat = 46

    var body: some View {
        GeometryReader { geo in
            let unit = (geo.size.width - inset * 2 - Theme.depth) / (openWidth + CGFloat(kinds.count - 1))
            let index = CGFloat(kinds.firstIndex(of: kind) ?? 0)
            BlockReveal(face: CGRect(x: inset + unit * index, y: inset, width: unit * openWidth,
                                     height: Self.height - inset * 2 - Theme.depth)) { onBlock in
                HStack(spacing: 0) {
                    ForEach(kinds, id: \.self) { k in
                        segment(k, onBlock: onBlock)
                            .frame(width: k == kind ? unit * openWidth : unit, height: Self.height - Theme.depth)
                    }
                }
                .padding(.leading, inset)
            }
            .simultaneousGesture(slide(across: geo.size.width))
        }
        .frame(height: Self.height)
        .background(Theme.surface)
        .overlay(Rectangle().strokeBorder(Theme.separator).allowsHitTesting(false))
        .fitsBox()
    }

    private func segment(_ k: EntryKind, onBlock: Bool) -> some View {
        let on = k == kind
        return Button { choose(k) } label: {
            HStack(spacing: 8) {
                KindArrow(kind: k, chosen: on)
                    .foregroundStyle(onBlock ? Tone.main.label : Theme.textSecondary)
                if on {
                    Text(k.title)
                        .font(.subheadline.weight(.bold))
                        .fixedSize()
                        .transition(Theme.Motion.swap)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(k.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Thirds of the whole control, not the segments' current widths: those move
    /// under the finger as the chosen one opens.
    private func slide(across width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { drag in
                let third = Int(drag.location.x / (width / CGFloat(kinds.count)))
                choose(kinds[min(max(third, 0), kinds.count - 1)])
            }
    }

    private func choose(_ k: EntryKind) {
        guard k != kind else { return }
        withAnimation(reduceMotion ? Theme.Motion.fade : Theme.Motion.glide) { kind = k }
    }
}

/// The arrow of a kind. When its kind is chosen it arrives the way the money
/// goes: Debit flies out to the upper right, Credit drops in from there, and
/// Transfer turns half way round.
private struct KindArrow: View {
    let kind: EntryKind
    let chosen: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrivals = 0

    private struct Pose {
        var x = 0.0, y = 0.0, angle = 0.0, opacity = 1.0
    }

    private var start: Pose {
        switch kind {
        case .debit: Pose(x: -13, y: 13, opacity: 0)
        case .credit: Pose(x: 13, y: -13, opacity: 0)
        case .transfer: Pose(angle: -180)
        case .writeOff: Pose()
        }
    }

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.system(size: 14, weight: .bold))
            .keyframeAnimator(initialValue: Pose(), trigger: arrivals) { arrow, pose in
                arrow
                    .offset(x: pose.x, y: pose.y)
                    .rotationEffect(.degrees(pose.angle))
                    .opacity(pose.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.x) { MoveKeyframe(start.x); CubicKeyframe(0, duration: 0.34) }
                KeyframeTrack(\.y) { MoveKeyframe(start.y); CubicKeyframe(0, duration: 0.34) }
                KeyframeTrack(\.angle) { MoveKeyframe(start.angle); CubicKeyframe(0, duration: 0.38) }
                KeyframeTrack(\.opacity) { MoveKeyframe(start.opacity); LinearKeyframe(1, duration: 0.16) }
            }
            .onChange(of: chosen) { if chosen, !reduceMotion { arrivals += 1 } }
    }
}

// MARK: - One of many, in a menu

/// A row that opens a menu: what it sets on the left, the current choice on the right.
struct PickRow<Option: Hashable>: View {
    let title: String
    let options: [Option]
    @Binding var selection: Option
    var symbol: (Option) -> String? = { _ in nil }
    let name: (Option) -> String

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.self) { o in
                    if let symbol = symbol(o) { Label(name(o), systemImage: symbol) } else { Text(name(o)) }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(title).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                if let symbol = symbol(selection) {
                    Image(systemName: symbol).font(.subheadline).foregroundStyle(Theme.textSecondary)
                }
                Text(name(selection)).fontWeight(.semibold).foregroundStyle(Theme.accent).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityValue(name(selection))
    }
}

// MARK: - A number to step up and down

/// − and + in two boxes that share an edge.
struct BoxStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: -1) {
            step("minus", by: -1)
            step("plus", by: 1)
        }
    }

    private func step(_ symbol: String, by n: Int) -> some View {
        let can = range.contains(value + n)
        return Button { Haptics.select(); value += n } label: {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(can ? Theme.textPrimary : Theme.textTertiary.opacity(0.5))
                .frame(width: 46, height: 36)
                .overlay(Rectangle().strokeBorder(Theme.outline))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(!can)
    }
}

// MARK: - Two to four short choices, equal widths

struct SegmentSwitch<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    var symbol: (Option) -> String? = { _ in nil }
    let title: (Option) -> String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let inset: CGFloat = 3
    private let height: CGFloat = 46

    var body: some View {
        GeometryReader { geo in
            let width = (geo.size.width - inset * 2 - Theme.depth) / CGFloat(max(options.count, 1))
            let index = CGFloat(options.firstIndex(of: selection) ?? 0)
            BlockReveal(face: CGRect(x: inset + width * index, y: inset, width: width, height: height - inset * 2 - Theme.depth)) { onBlock in
                HStack(spacing: 0) {
                    ForEach(options, id: \.self) { o in
                        Button {
                            guard o != selection else { return }
                            Haptics.select()
                            withAnimation(reduceMotion ? Theme.Motion.fade : Theme.Motion.glide) { selection = o }
                        } label: {
                            HStack(spacing: 6) {
                                if let symbol = symbol(o) { Image(systemName: symbol).font(.caption.weight(.semibold)) }
                                Text(title(o)).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                            }
                            .foregroundStyle(onBlock ? Tone.main.label : Theme.textSecondary)
                            .padding(.horizontal, 6)
                            .frame(width: width, height: height - Theme.depth)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(o == selection ? .isSelected : [])
                    }
                }
                .padding(.leading, inset)
            }
        }
        .frame(height: height)
        .background(Theme.surface)
        .overlay(Rectangle().strokeBorder(Theme.separator).allowsHitTesting(false))
        .fitsBox()
    }
}

// MARK: - A scrolling row of choices, widths by title

/// Boxes in a row, with one block that slides to the chosen one.
struct ChipSlider<Option: Hashable>: View {
    let options: [Option]
    let selection: Option
    let title: (Option) -> String
    /// Called for every tap, also on the chosen chip (Custom opens its dates again).
    let onSelect: (Option) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames: [Option: CGRect] = [:]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                BlockReveal(face: frames[selection] ?? .zero) { onBlock in
                    HStack(spacing: 8) {
                        ForEach(options, id: \.self) { o in chip(o, onBlock: onBlock) }
                    }
                }
                .coordinateSpace(.named("chips"))
                // Drawn 36 points high, touchable over 44. The sides need room too.
                .padding(.vertical, 4)
                .padding(.trailing, Theme.depth)
            }
            .scrollIndicators(.hidden)
            .padding(.vertical, -4)
            .fadesAtEdges()
            .onChange(of: selection) {
                withAnimation(reduceMotion ? nil : Theme.Motion.glide) { proxy.scrollTo(selection, anchor: .center) }
            }
        }
    }

    @ViewBuilder private func chip(_ o: Option, onBlock: Bool) -> some View {
        let label = Text(title(o))
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .fitsBox()
        if onBlock {
            label
        } else {
            Button {
                Haptics.select()
                withAnimation(reduceMotion ? Theme.Motion.fade : Theme.Motion.glide) { onSelect(o) }
            } label: {
                label
                    .foregroundStyle(Theme.textPrimary)
                    .overlay(Rectangle().strokeBorder(Theme.outline))
                    .contentShape(Rectangle().inset(by: -4))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(o == selection ? .isSelected : [])
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("chips")) } action: { frames[o] = $0 }
            .id(o)
        }
    }
}

extension View {
    /// For a row that scrolls sideways: an edge with more behind it fades out instead
    /// of slicing whatever is there.
    func fadesAtEdges() -> some View { modifier(EdgeFade()) }
}

private struct EdgeFade: ViewModifier {
    private struct Hidden: Equatable { var left = false, right = false }
    @State private var hidden = Hidden()

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Hidden.self) { g in
                Hidden(left: g.contentOffset.x > 2, right: g.contentOffset.x + g.containerSize.width < g.contentSize.width - 2)
            } action: { _, now in withAnimation(Theme.Motion.fade) { hidden = now } }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(hidden.left ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing).frame(width: 28)
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(hidden.right ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: 28)
                }
                .padding(.vertical, -4)
            }
    }
}

// MARK: - On or off by itself

/// Something that is on or off by itself (a filter, a tag, a person). For "one of
/// these", use `SegmentSwitch` or `ChipSlider`.
struct Chip: View {
    let title: String
    var symbol: String? = nil
    var selected = false
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol).font(.caption.weight(.semibold))
                        .foregroundStyle(selected ? Tone.main.label : Theme.textSecondary)
                }
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            .padding(.horizontal, 13)
            .frame(height: 36)
            .fitsBox()
        }
        .buttonStyle(ChipStyle(selected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Flat with an outline until it is selected; then it stands up as a block, whose sides
/// stick out past its own frame so its neighbours don't move.
struct ChipStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shift = selected && configuration.isPressed ? Theme.depth : 0
        configuration.label
            .foregroundStyle(selected ? Tone.main.label : Theme.textPrimary)
            .offset(x: shift, y: shift)
            .background {
                Rectangle().fill(configuration.isPressed ? Theme.raised : .clear)
                    .strokeBorder(Theme.outline)
                    .opacity(selected ? 0 : 1)
                Block(tone: .main, down: !selected || configuration.isPressed)
                    .padding([.trailing, .bottom], -Theme.depth)
                    .opacity(selected ? 1 : 0)
            }
            .contentShape(Rectangle().inset(by: -4))
            .animation(configuration.isPressed ? Theme.Motion.press : Theme.Motion.release, value: configuration.isPressed)
            .animation(Theme.Motion.snappy, value: selected)
            // These timings are for its looks. When its row moves, it moves with the row.
            .geometryGroup()
    }
}

/// The box in front of a row when several rows can be chosen.
struct TickBox: View {
    let on: Bool

    var body: some View {
        Rectangle().fill(on ? Tone.main.color : .clear)
            .strokeBorder(on ? Tone.main.color : Theme.outline, lineWidth: 1.5)
            .frame(width: 22, height: 22)
            .overlay {
                if on {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Tone.main.label)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .animation(Theme.Motion.snappy, value: on)
            .accessibilityHidden(true)
    }
}

/// A grid of icons to choose one from.
struct IconGrid: View {
    let symbols: [String]
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 10) {
            ForEach(symbols, id: \.self) { s in
                Button {
                    Haptics.select()
                    withAnimation(Theme.Motion.snappy) { selection = s }
                } label: {
                    CategoryGlyph(icon: s, tint: selection == s ? Tone.main.label : Theme.textSecondary, size: 19)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(ChipStyle(selected: selection == s))
                .accessibilityLabel(s.replacingOccurrences(of: ".", with: " "))
                .accessibilityAddTraits(selection == s ? .isSelected : [])
            }
        }
    }
}

/// Every switch in the app: a square knob in a square track. The whole row can be
/// tapped; VoiceOver sees an ordinary switch.
struct BoxSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            Haptics.select()
            withAnimation(Theme.Motion.snappy) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 12) {
                configuration.label.foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                track(on: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }

    private func track(on: Bool) -> some View {
        let tone: Tone = on ? .main : .quiet
        return Rectangle().fill(on ? tone.tile : .clear)
            .strokeBorder(tone.color)
            .frame(width: 50, height: 28)
            .overlay(alignment: on ? .trailing : .leading) {
                Block(tone: tone, depth: 2).frame(width: 22, height: 22).padding(3)
            }
    }
}
