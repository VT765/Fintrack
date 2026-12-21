import SwiftUI

// MARK: - Debit / Credit / Transfer

struct KindSwitcher: View {
    @Binding var kind: EntryKind
    var namespace: Namespace.ID

    var body: some View {
        HStack(spacing: 4) {
            ForEach(EntryKind.userKinds, id: \.self) { k in
                let selected = k == kind
                Button {
                    withAnimation(Theme.Motion.spring) { kind = k }
                } label: {
                    Text(k.title)
                        .scaledFont(15, weight: .semibold)
                        .foregroundStyle(selected ? Color.black : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .scaledFrame(height: 32)
                        .background {
                            if selected {
                                Capsule().fill(tint(k))
                                    .matchedGeometryEffect(id: "kind", in: namespace)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.surface, in: Capsule())
    }

    private func tint(_ k: EntryKind) -> Color {
        switch k {
        case .debit: .white
        case .credit: Theme.green
        case .transfer: Theme.blue
        case .writeOff: Theme.textSecondary
        }
    }
}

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
                    VStack(spacing: 6) {
                        Image(systemName: "square.grid.2x2")
                            .scaledFont(19, weight: .medium)
                            .foregroundStyle(Theme.textPrimary)
                            .scaledFrame(width: 50, height: 50)
                            .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        Text("More").scaledFont(11, weight: .medium).foregroundStyle(Theme.textSecondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .frame(maxWidth: .infinity)
                .accessibilityLabel("More categories")
            }
        }
        .padding(.vertical, 4)
        .scaledFrame(height: 82)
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
                .presentationBackground(Theme.surface)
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Categories").scaledFont(17, weight: .semibold)
                    Spacer()
                    Text("Hold for sub-categories").scaledFont(12).foregroundStyle(Theme.textSecondary)
                }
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
            }
            .padding(20)
        }
    }
}

struct CategoryTile: View {
    let category: Category
    var subtitle: String?
    var hasSubs: Bool
    var selected: Bool

    var body: some View {
        let color = Theme.categoryIcon(category.colorHex)
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                CategoryGlyph(icon: category.icon, tint: color, size: 21)
                    .scaledFrame(width: 50, height: 50)
                    .background(color.opacity(selected ? 0.3 : 0.14),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(selected ? color : .clear, lineWidth: 2))
                if hasSubs {
                    Circle().fill(selected ? color : Theme.textTertiary)
                        .scaledFrame(width: 6, height: 6)
                        .offset(x: -6, y: 6)
                }
            }
            Text(subtitle ?? category.name)
                .scaledFont(11, weight: selected ? .bold : .medium)
                .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: 68)
        }
        .scaleEffect(selected ? 1.06 : 1)
        .animation(Theme.Motion.bouncy, value: selected)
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
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                CategoryBadge(icon: parent.icon, color: parent.colorHex, size: 44)
                VStack(alignment: .leading) {
                    Text(parent.name).scaledFont(17, weight: .semibold)
                    Text("Pick a sub-category (optional)").scaledFont(12).foregroundStyle(Theme.textSecondary)
                }
            }
            FlowLayout(spacing: 8) {
                PillChip(title: "Just \(parent.name)", selected: selectedId == parent.id, tint: Theme.category(parent.colorHex)) {
                    onPick(parent.id); dismiss()
                }
                ForEach(subs) { s in
                    PillChip(title: s.name, selected: selectedId == s.id, tint: Theme.category(parent.colorHex)) {
                        onPick(s.id); dismiss()
                    }
                }
            }
            Spacer()
        }
        .padding(24)
    }
}

// MARK: - Transfer

struct TransferPicker: View {
    let accounts: [Account]
    @Binding var from: UUID?
    @Binding var to: UUID?
    @State private var spin = 0.0

    var body: some View {
        HStack(spacing: 10) {
            side(title: "From", selection: $from, exclude: nil)
            Button {
                Haptics.tap()
                withAnimation(Theme.Motion.bouncy) {
                    swap(&from, &to)
                    spin += 180
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .scaledFont(14, weight: .bold)
                    .foregroundStyle(.black)
                    .scaledFrame(width: 36, height: 36)
                    .background(Theme.blue, in: Circle())
                    .rotationEffect(.degrees(spin))
            }
            .buttonStyle(PressableStyle())
            side(title: "To", selection: $to, exclude: from)
        }
        .scaledFrame(height: 82)
    }

    private func side(title: String, selection: Binding<UUID?>, exclude: UUID?) -> some View {
        let acct = accounts.first { $0.id == selection.wrappedValue }
        return Menu {
            ForEach(accounts.filter { $0.id != exclude }) { a in
                Button { selection.wrappedValue = a.id } label: { Label(a.name, systemImage: a.kind.symbol) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(title.uppercased()).scaledFont(11, weight: .bold).tracking(1).foregroundStyle(Theme.textSecondary)
                HStack(spacing: 6) {
                    Image(systemName: acct?.kind.symbol ?? "questionmark").foregroundStyle(Theme.blue)
                    Text(acct?.name ?? "Choose").scaledFont(15, weight: .semibold).lineLimit(1)
                }
                .foregroundStyle(Theme.textPrimary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).strokeBorder(Theme.blue.opacity(0.3)))
        }
    }
}

// MARK: - Meta bar (date · account · note · tags)

/// One segment of the full-width meta bar: icon and title, centred.
struct MetaSegment: View {
    let symbol: String
    let title: String
    var dimmed = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .scaledFont(13, weight: .semibold)
                .foregroundStyle(dimmed ? Theme.textSecondary : Theme.textPrimary)
            Text(title)
                .scaledFont(13, weight: .semibold)
                .foregroundStyle(dimmed ? Theme.textSecondary : Theme.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .scaledFrame(height: 40)
        .contentShape(Rectangle())
    }
}

/// A full-width bar split into equal, centred segments with thin dividers.
struct MetaBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 0) {
            Group(subviews: content) { subviews in
                ForEach(Array(subviews.enumerated()), id: \.offset) { i, sub in
                    if i > 0 {
                        Rectangle().fill(Theme.separator).scaledFrame(width: 1, height: 22)
                    }
                    sub
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.separator))
    }
}

struct DateSheet: View {
    @Binding var date: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                PillChip(title: "Today", selected: Calendar.current.isDateInToday(date)) { date = .now; dismiss() }
                PillChip(title: "Yesterday", selected: Calendar.current.isDateInYesterday(date)) {
                    date = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now; dismiss()
                }
                Spacer()
                Button("Done") { dismiss() }.scaledFont(17, weight: .semibold)
            }
            DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: [.date])
                .datePickerStyle(.graphical)
        }
        .padding(20)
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
                            Image(systemName: "pin.fill").scaledFont(9, weight: .bold).foregroundStyle(Theme.textSecondary)
                        }
                        Text("#\(t.name)").scaledFont(13, weight: .semibold).lineLimit(1)
                        Image(systemName: "xmark").scaledFont(8, weight: .heavy).opacity(0.6)
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 9)
                    .scaledFrame(height: 26)
                    .background(Theme.elevated, in: Capsule())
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
    let saveTint: Color
    let canSave: Bool
    let showOperators: Bool
    let onKey: (Calculator.Key) -> Void
    let onSave: () -> Void

    @Scaled private var keyHeight: CGFloat = 48

    var body: some View {
        VStack(spacing: 8) {
            if showOperators {
                HStack(spacing: 8) {
                    opKey("÷", .op(.divide), label: "Divide")
                    opKey("×", .op(.multiply), label: "Multiply")
                    opKey("−", .op(.subtract), label: "Minus")
                    opKey("+", .op(.add), label: "Plus")
                    opKey("%", .percent, label: "Percent")
                    opKey("AC", .clear, tint: Theme.red, label: "Clear")
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // 7 8 9 ⌫ / 4 5 6 Save / 1 2 3 Save / 0 0 . Save: 0 covers two keys,
            // "." sits beside it, and Save is one tall key down the right side.
            KeypadLayout(spacing: 8, keyHeight: keyHeight) {
                digit(7); digit(8); digit(9); backspaceKey
                digit(4); digit(5); digit(6)
                digit(1); digit(2); digit(3)
                digit(0); key(Text("."), .dot, label: "Decimal point")
                saveKey
            }
        }
        .animation(Theme.Motion.spring, value: showOperators)
    }

    private func digit(_ n: Int) -> some View {
        key(Text("\(n)"), .digit(n), label: "\(n)")
    }

    private func keyFace<L: View>(_ content: L) -> some View {
        content
            .scaledFont(23, weight: .medium, design: .rounded)
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: keyHeight)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func key<L: View>(_ content: L, _ k: Calculator.Key, label: String) -> some View {
        Button { onKey(k) } label: { keyFace(content) }
            .buttonStyle(KeyStyle())
            .accessibilityLabel(label)
    }

    /// ⌫ deletes one character; holding it clears everything.
    private var backspaceKey: some View {
        Button { onKey(.backspace) } label: { keyFace(Image(systemName: "delete.left")) }
            .buttonStyle(KeyStyle())
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                Haptics.warning()
                onKey(.clear)
            })
            .accessibilityLabel("Delete")
            .accessibilityHint("Hold to clear")
            .accessibilityAction(named: "Clear") { onKey(.clear) }
    }

    private func opKey(_ title: String, _ k: Calculator.Key, tint: Color = Theme.textPrimary, label: String) -> some View {
        Button { onKey(k) } label: {
            Text(title)
                .scaledFont(18, weight: .semibold, design: .rounded)
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity)
                .scaledFrame(height: 34)
                .background(Theme.elevated, in: Capsule())
        }
        .buttonStyle(KeyStyle())
        .accessibilityLabel(label)
    }

    private var saveKey: some View {
        Button(action: onSave) {
            VStack(spacing: 4) {
                Image(systemName: "checkmark").scaledFont(18, weight: .bold)
                Text(saveTitle).scaledFont(16, weight: .bold, design: .rounded)
                Text(saveSubtitle).scaledFont(10, weight: .semibold)
                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8).opacity(0.75)
                    .padding(.horizontal, 4)
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(saveTint.opacity(canSave ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .animation(Theme.Motion.spring, value: saveTint)
        }
        .buttonStyle(KeyStyle(scale: 0.95))
        .accessibilityLabel("\(saveTitle), \(saveSubtitle)")
        .accessibilityIdentifier("saveButton")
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

/// Round button beside the amount that shows or hides the operator row.
struct CalculatorToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            Haptics.select()
            isOn.toggle()
        } label: {
            CalculatorGlyph()
                .foregroundStyle(isOn ? Color.black : Theme.textPrimary)
                .scaledFrame(width: 15, height: 19)
                .scaledFrame(width: 34, height: 34)
                .background(Circle().fill(isOn ? Color.white : Theme.surface))
                .overlay(Circle().strokeBorder(isOn ? .clear : Theme.separator))
        }
        .buttonStyle(KeyStyle(scale: 0.9))
        .accessibilityLabel("Calculator")
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// A small calculator drawing (SF Symbols has no calculator): a body, a
/// display bar and a 3 × 3 grid of keys.
struct CalculatorGlyph: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, line = max(1.4, w * 0.1)
            let body = CGRect(x: line / 2, y: line / 2, width: w - line, height: h - line)
            ctx.stroke(Path(roundedRect: body, cornerRadius: w * 0.2), with: .foreground, lineWidth: line)
            let inset = w * 0.24
            let display = CGRect(x: inset, y: h * 0.17, width: w - inset * 2, height: h * 0.17)
            ctx.fill(Path(roundedRect: display, cornerRadius: 1), with: .foreground)
            let dot = w * 0.13
            let cols = 3, rows = 3
            let gx = (w - inset * 2 - dot) / CGFloat(cols - 1)
            let top = h * 0.46, gy = (h * 0.82 - top - dot) / CGFloat(rows - 1)
            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(x: inset + CGFloat(c) * gx, y: top + CGFloat(r) * gy, width: dot, height: dot)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: dot * 0.3), with: .foreground)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct KeyStyle: ButtonStyle {
    var scale: CGFloat = 0.9
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? 0.12 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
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
