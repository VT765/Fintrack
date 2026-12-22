import SwiftUI

// MARK: - Categories

/// The category row on the Add screen: the first few categories (the
/// selected one always among them) and a More tile that opens every
/// category in a drawer from the bottom. No sideways scrolling.
struct CategoryRail: View {
    let categories: [Category]
    let subcategories: (Category) -> [Category]
    let selectedId: UUID?
    var dimmed = false
    let onSelect: (Category) -> Void
    let onOpenSubs: (Category) -> Void

    /// How many categories sit in the row before More.
    static let visible = 4
    @State private var showAll = false

    private func isSelected(_ c: Category) -> Bool {
        !dimmed && (c.id == selectedId || subcategories(c).contains { $0.id == selectedId })
    }

    /// The first few, with the selected category swapped into the last slot
    /// when it would otherwise be hidden in the drawer.
    private var shown: [Category] {
        var list = Array(categories.prefix(Self.visible))
        if let sel = categories.first(where: isSelected), !list.contains(where: { $0.id == sel.id }), !list.isEmpty {
            list[list.count - 1] = sel
        }
        return list
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(shown) { c in
                tile(c).frame(maxWidth: .infinity)
            }
            if categories.count > shown.count {
                Button {
                    Haptics.select()
                    showAll = true
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 21, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 56, height: 56)
                            .background(Theme.background)
                            .overlay(Rectangle().strokeBorder(Theme.outline))
                        Text("More").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.textSecondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .frame(maxWidth: .infinity)
                .accessibilityLabel("More categories")
            }
        }
        .frame(height: 92, alignment: .top)
        .opacity(dimmed ? 0.35 : 1)
        .sheet(isPresented: $showAll) {
            CategoryDrawer(categories: categories, subcategories: subcategories, isSelected: isSelected,
                           onSelect: { c in showAll = false; onSelect(c) },
                           onOpenSubs: { c in
                               showAll = false
                               Task { try? await Task.sleep(for: .seconds(0.35)); onOpenSubs(c) }
                           })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func tile(_ c: Category) -> some View {
        let subs = subcategories(c)
        let selectedSub = subs.first { $0.id == selectedId }
        return CategoryTile(category: c, subtitle: selectedSub?.name, hasSubs: !subs.isEmpty, selected: isSelected(c))
            .onTapGesture { onSelect(c) }
            .onLongPressGesture(minimumDuration: 0.35) {
                guard !subs.isEmpty else { return }
                Haptics.tap()
                onOpenSubs(c)
            }
    }
}

/// Every category in a grid, in a drawer from the bottom of the Add screen.
struct CategoryDrawer: View {
    let categories: [Category]
    let subcategories: (Category) -> [Category]
    let isSelected: (Category) -> Bool
    let onSelect: (Category) -> Void
    let onOpenSubs: (Category) -> Void

    var body: some View {
        SheetPage(title: "Categories") {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 16) {
                        ForEach(categories) { c in
                            let subs = subcategories(c)
                            CategoryTile(category: c, subtitle: subs.first { isSelected(c) && $0.id != c.id && isSelected($0) }?.name,
                                         hasSubs: !subs.isEmpty, selected: isSelected(c))
                                .onTapGesture { Haptics.select(); onSelect(c) }
                                .onLongPressGesture(minimumDuration: 0.35) {
                                    guard !subs.isEmpty else { return }
                                    Haptics.tap()
                                    onOpenSubs(c)
                                }
                        }
                    }
                    Text("A dot means there are sub-categories. Hold the tile to pick one.")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }
}

/// A category to tap. Choosing it stands the tile up as a white block.
struct CategoryTile: View {
    let category: Category
    var subtitle: String?
    var hasSubs: Bool
    var selected: Bool

    var body: some View {
        let tint = selected ? Tone.main.label : Tone.neutral.color
        let name = subtitle ?? category.name
        VStack(spacing: 6) {
            CategoryGlyph(icon: category.icon, tint: tint, size: 23)
                .frame(width: 56, height: 56)
                .background {
                    // Solid underneath, so the dial behind the amount doesn't show through.
                    Theme.background
                    Tone.neutral.tile
                    Block(tone: .main, down: !selected)
                        .padding([.trailing, .bottom], -Theme.depth)
                        .opacity(selected ? 1 : 0)
                }
                .overlay(alignment: .topTrailing) {
                    // A dot means it has sub-categories to choose from.
                    if hasSubs {
                        Rectangle().fill(tint)
                            .frame(width: 5, height: 5)
                            .padding(7)
                    }
                }
            Text(name)
                .font(.system(size: 11, weight: selected ? .bold : .medium))
                .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                // Two lines, so "Bills & Utilities" is not cut. A single long word
                // ("Entertainment") shrinks a little instead of breaking in half.
                .lineLimit(name.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 74, minHeight: 27, alignment: .top)
        }
        .animation(Theme.Motion.snappy, value: selected)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(subtitle.map { "\(category.name), \($0)" } ?? category.name)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

struct SubcategorySheet: View {
    let parent: Category
    let subs: [Category]
    let selectedId: UUID?
    let onPick: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(title: parent.name) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        CategoryBadge(icon: parent.icon, size: 40)
                        Text("Pick a sub-category, or keep the whole category.").font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                    FlowLayout(spacing: 9) {
                        Chip(title: "Just \(parent.name)", selected: selectedId == parent.id) {
                            onPick(parent.id); dismiss()
                        }
                        ForEach(subs) { s in
                            Chip(title: s.name, selected: selectedId == s.id) {
                                onPick(s.id); dismiss()
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }
}

// MARK: - Transfer

struct TransferPicker: View {
    let accounts: [Account]
    @Binding var from: UUID?
    @Binding var to: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = 0.0

    var body: some View {
        HStack(spacing: 10) {
            side(title: "From", selection: $from, exclude: nil)
            Button {
                Haptics.tap()
                withAnimation(reduceMotion ? Theme.Motion.fade : Theme.Motion.bouncy) {
                    swap(&from, &to)
                    if !reduceMotion { spin += 180 }
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 14, weight: .bold))
                    .rotationEffect(.degrees(spin))
                    .frame(width: 36, height: 41)
            }
            .buttonStyle(BlockStyle(tone: .key))
            .accessibilityLabel("Swap accounts")
            side(title: "To", selection: $to, exclude: from)
        }
        .frame(height: 92)
    }

    private func side(title: String, selection: Binding<UUID?>, exclude: UUID?) -> some View {
        let acct = accounts.first { $0.id == selection.wrappedValue }
        return Menu {
            ForEach(accounts.filter { $0.id != exclude }) { a in
                Button { selection.wrappedValue = a.id } label: { Label(a.name, systemImage: a.kind.symbol) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).caps().foregroundStyle(Theme.textSecondary)
                HStack(spacing: 6) {
                    Image(systemName: acct?.kind.symbol ?? "questionmark").foregroundStyle(Theme.textSecondary)
                    Text(acct?.name ?? "Choose").font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                .foregroundStyle(Theme.textPrimary)
            }
            .fitsBox(.xLarge)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(Theme.surface)
            .overlay(Rectangle().strokeBorder(Theme.outline))
        }
        .accessibilityLabel("\(title), \(acct?.name ?? "choose an account")")
    }
}

// MARK: - Meta bar (date · account · note · tags)

/// One segment of the full-width meta bar: icon and title, centred. The icon
/// lights up once there is something set.
struct MetaSegment: View {
    let symbol: String
    let title: String
    var isSet = true
    /// The title stays bright when it names a value that is there by default ("Today").
    var dimmed = false
    /// Off inside a `Menu`: its label draws the outgoing symbol in the wrong place.
    var morphs = true

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isSet ? Theme.textPrimary : Theme.textSecondary)
                .contentTransition(morphs ? .symbolEffect(.replace) : .identity)
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(dimmed ? Theme.textSecondary : Theme.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .contentShape(Rectangle())
        .animation(Theme.Motion.snappy, value: isSet)
    }
}

/// A full-width bar of segments with thin dividers between them.
struct MetaBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        FairRow {
            Group(subviews: content) { subviews in
                // By identity, not by position: a segment slides to its new place when others come or go.
                ForEach(Array(subviews.enumerated()), id: \.element.id) { i, sub in
                    sub.overlay(alignment: .leading) {
                        if i > 0 { Theme.separator.frame(width: 1, height: 22) }
                    }
                }
            }
        }
        .background(Theme.surface)
        .overlay(Rectangle().strokeBorder(Theme.separator).allowsHitTesting(false))
        .fitsBox(.xLarge)
    }
}

/// Side by side with nothing between. Each view gets the width it asks for and an equal
/// part of what is left. When there isn't enough, views with a negative layout priority
/// give way first, and after them only the widest: so a long note is shortened, and
/// "Yesterday" next to it is not.
nonisolated struct FairRow: Layout {
    /// What a view that gives way first still keeps: its icon and a few letters.
    private let least: CGFloat = 72

    private func widths(_ subviews: Subviews, in total: CGFloat) -> [CGFloat] {
        var widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        func over() -> CGFloat { widths.reduce(0, +) - total }
        for i in widths.indices where subviews[i].priority < 0 && over() > 0 {
            widths[i] = max(widths[i] - over(), min(widths[i], least))
        }
        if over() <= 0 {
            let extra = -over() / CGFloat(max(widths.count, 1))
            return widths.map { $0 + extra }
        }
        // The widest that still fits everyone: narrower views keep their width and
        // leave their share to the others.
        var left = total, widest = total
        for (i, w) in widths.sorted().enumerated() {
            widest = left / CGFloat(widths.count - i)
            if w >= widest { break }
            left -= w
        }
        return widths.map { min($0, widest) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(width: proposal.replacingUnspecifiedDimensions(by: CGSize(width: sizes.reduce(0) { $0 + $1.width }, height: 0)).width,
                      height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (view, width) in zip(subviews, widths(subviews, in: bounds.width)) {
            view.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}

struct DateSheet: View {
    /// Tall enough for a month of six weeks.
    static let height: CGFloat = 610

    @Binding var date: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(title: "Date", action: "Done", perform: { dismiss() }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 9) {
                    Chip(title: "Today", selected: Calendar.current.isDateInToday(date)) { date = .now; dismiss() }
                    Chip(title: "Yesterday", selected: Calendar.current.isDateInYesterday(date)) {
                        date = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now; dismiss()
                    }
                }
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: [.date])
                    .datePickerStyle(.graphical)
                    .tint(Theme.calendarTint)
            }
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - Tags under the amount

/// Small #tag chips; tap one to remove it.
struct TagChips: View {
    let names: [(id: UUID, name: String)]
    var pinned: Set<UUID> = []
    let onRemove: (UUID) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(names, id: \.id) { t in
                Button {
                    Haptics.select()
                    onRemove(t.id)
                } label: {
                    HStack(spacing: 3) {
                        if pinned.contains(t.id) {
                            Image(systemName: "pin.fill").font(.system(size: 9, weight: .bold))
                        }
                        Text("#\(t.name)").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Image(systemName: "xmark").font(.system(size: 8, weight: .heavy)).opacity(0.7)
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .background(Tone.neutral.tile)
                    .contentShape(Rectangle().inset(by: -9))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(pinned.contains(t.id) ? "Tag \(t.name), pinned" : "Tag \(t.name)")
                .accessibilityHint("Double tap to remove")
            }
        }
    }
}

// MARK: - Keypad

/// The original number pad. The operators (÷ × − + % AC) live in a row that
/// slides in only when the calculator button is on.
struct Keypad: View {
    let saveTitle: String
    let saveSubtitle: String
    /// A closure, so that typing redraws the pad and not the whole screen.
    let canSave: () -> Bool
    /// Change it inside an animation: the row and the page around it then move as one.
    let showOperators: Bool
    let keyHeight: CGFloat
    let onKey: (Calculator.Key) -> Void
    let onSave: () -> Void

    /// What the row of operators adds to the height.
    static let operatorRow: CGFloat = 46

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            if showOperators {
                HStack(spacing: 8) {
                    opKey("÷", .op(.divide), label: "Divide")
                    opKey("×", .op(.multiply), label: "Multiply")
                    opKey("−", .op(.subtract), label: "Minus")
                    opKey("+", .op(.add), label: "Plus")
                    opKey("%", .percent, label: "Percent")
                    opKey("AC", .clear, label: "Clear")
                }
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
            // 7 8 9 ⌫ / 4 5 6 Save / 1 2 3 Save / 0 0 . Save: 0 covers two keys,
            // "." sits beside it, and Save is one tall key down the right side.
            KeypadLayout(spacing: 8, keyHeight: keyHeight) {
                digit(7); digit(8); digit(9); backspaceKey
                digit(4); digit(5); digit(6)
                digit(1); digit(2); digit(3)
                digit(0); key(Text("."), .dot, label: "Decimal point")
                SaveKey(title: saveTitle, subtitle: saveSubtitle, ready: canSave(), action: onSave)
            }
            // The row above pushes the pad as one piece. Without this, a key that is just
            // going down or standing up would take its share of the move at its own pace.
            .geometryGroup()
        }
    }

    private func digit(_ n: Int) -> some View {
        key(Text("\(n)"), .digit(n), label: "\(n)")
    }

    private func key<L: View>(_ content: L, _ k: Calculator.Key, label: String) -> some View {
        Button { onKey(k) } label: { keyFace(content) }
            .buttonStyle(BlockStyle(tone: .key))
            .accessibilityLabel(label)
    }

    private func keyFace<L: View>(_ content: L) -> some View {
        content
            .font(.system(size: 25, weight: .medium))
            .frame(maxWidth: .infinity)
            .frame(height: keyHeight - Theme.depth)
    }

    /// ⌫ deletes one character; holding it clears everything.
    private var backspaceKey: some View {
        Button { onKey(.backspace) } label: { keyFace(Image(systemName: "delete.left").font(.system(size: 22)).foregroundStyle(Theme.textSecondary)) }
            .buttonStyle(BlockStyle(tone: .key))
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                Haptics.warning()
                onKey(.clear)
            })
            .accessibilityLabel("Delete")
            .accessibilityHint("Hold to clear")
            .accessibilityAction(named: "Clear") { onKey(.clear) }
    }

    private func opKey(_ title: String, _ k: Calculator.Key, label: String) -> some View {
        Button { onKey(k) } label: {
            Text(title)
                .font(.system(size: 18, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 38 - Theme.depth)
        }
        .buttonStyle(BlockStyle(tone: .key))
        .accessibilityLabel(label)
    }
}

/// The tall key. Until there is an amount it lies flat, only an outline; then it stands
/// up in white and a light passes over it once.
private struct SaveKey: View {
    let title: String
    let subtitle: String
    let ready: Bool
    let action: () -> Void
    @State private var glints = 0

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: "checkmark").font(.system(size: 19, weight: .semibold))
                    .symbolEffect(.bounce, value: ready)
                Text(title).font(.system(size: 17, weight: .bold))
                Text(subtitle).font(.system(size: 10, weight: .semibold))
                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
                    .contentTransition(.interpolate)
                    .padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(Style(ready: ready, glints: glints))
        .onChange(of: ready) { if ready { glints += 1 } }
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityIdentifier("saveButton")
    }

    private struct Style: ButtonStyle {
        let ready: Bool
        let glints: Int

        func makeBody(configuration: Configuration) -> some View {
            let down = !ready || configuration.isPressed
            let shift = down ? Theme.depth : 0
            configuration.label
                .foregroundStyle(ready ? Tone.main.label : Theme.textSecondary)
                .offset(x: shift, y: shift)
                .padding([.trailing, .bottom], Theme.depth)
                .background {
                    Rectangle().fill(Theme.surface).strokeBorder(Theme.outline)
                        .opacity(ready ? 0 : 1)
                    Block(tone: .main, down: down).opacity(ready ? 1 : 0)
                }
                .overlay { Shimmer(trigger: glints).padding([.trailing, .bottom], Theme.depth) }
                .contentShape(Rectangle())
                .animation(configuration.isPressed ? Theme.Motion.press : Theme.Motion.release, value: configuration.isPressed)
                .animation(Theme.Motion.release, value: ready)
        }
    }
}

/// Places the 13 keys of the pad on a 4-column grid, in this order:
/// 7 8 9 ⌫, 4 5 6, 1 2 3, 0 (two columns wide) and ".", then Save, which
/// fills the right column from the second row to the bottom.
struct KeypadLayout: Layout {
    var spacing: CGFloat
    var keyHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 320, height: keyHeight * 4 + spacing * 3)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let col = (bounds.width - spacing * 3) / 4
        func frame(_ c: Int, _ r: Int, cols: Int = 1, rows: Int = 1) -> CGRect {
            CGRect(x: bounds.minX + CGFloat(c) * (col + spacing), y: bounds.minY + CGFloat(r) * (keyHeight + spacing),
                   width: col * CGFloat(cols) + spacing * CGFloat(cols - 1),
                   height: keyHeight * CGFloat(rows) + spacing * CGFloat(rows - 1))
        }
        let frames = (0..<4).map { frame($0, 0) }               // 7 8 9 ⌫
            + (0..<3).map { frame($0, 1) }                        // 4 5 6
            + (0..<3).map { frame($0, 2) }                        // 1 2 3
            + [frame(0, 3, cols: 2), frame(2, 3)]                 // 0 .
            + [frame(3, 1, rows: 3)]                              // Save
        for (view, f) in zip(subviews, frames) {
            view.place(at: f.origin, proposal: ProposedViewSize(f.size))
        }
    }
}

/// Shows or hides the operator row.
struct CalculatorToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            Haptics.select()
            isOn.toggle()
        } label: {
            CalculatorGlyph()
                .frame(width: 15, height: 19)
                .frame(width: 34, height: 34)
        }
        .buttonStyle(ChipStyle(selected: isOn))
        .accessibilityLabel("Calculator")
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// A small calculator drawing (SF Symbols has no calculator): a body, a display bar and
/// a 3 × 3 grid of keys. A shape and not a canvas, so its colour fades with the button's.
nonisolated struct CalculatorGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height, line = max(1.4, w * 0.1)
        var p = Path(r.insetBy(dx: line / 2, dy: line / 2)).strokedPath(StrokeStyle(lineWidth: line))
        let inset = w * 0.24
        p.addRect(CGRect(x: r.minX + inset, y: r.minY + h * 0.17, width: w - inset * 2, height: h * 0.17))
        let dot = w * 0.13, top = h * 0.46
        let across = (w - inset * 2 - dot) / 2, down = (h * 0.82 - top - dot) / 2
        for row in 0..<3 {
            for column in 0..<3 {
                p.addRect(CGRect(x: r.minX + inset + CGFloat(column) * across, y: r.minY + top + CGFloat(row) * down,
                                 width: dot, height: dot))
            }
        }
        return p
    }
}

// MARK: - Flow layout for chips

nonisolated struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowH = max(rowH, size.height)
        }
        return CGSize(width: maxX, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowH = max(rowH, size.height)
        }
    }
}
