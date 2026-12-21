import SwiftUI

// MARK: - Debit / Credit / Transfer

struct KindSwitcher: View {
    @Binding var kind: EntryKind
    var namespace: Namespace.ID

    var body: some View {
        HStack(spacing: 4) {
            ForEach(EntryKind.allCases, id: \.self) { k in
                let selected = k == kind
                Button {
                    withAnimation(Theme.Motion.spring) { kind = k }
                } label: {
                    Text(k.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Color.black : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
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
        }
    }
}

// MARK: - Categories

struct CategoryRail: View {
    let categories: [Category]
    let subcategories: (Category) -> [Category]
    let selectedId: UUID?
    var dimmed = false
    let onSelect: (Category) -> Void
    let onOpenSubs: (Category) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(categories) { c in
                        let subs = subcategories(c)
                        let selectedSub = subs.first { $0.id == selectedId }
                        let isSelected = !dimmed && (c.id == selectedId || selectedSub != nil)
                        CategoryTile(category: c, subtitle: selectedSub?.name, hasSubs: !subs.isEmpty, selected: isSelected)
                            .id(c.id)
                            .onTapGesture { onSelect(c) }
                            .onLongPressGesture(minimumDuration: 0.35) {
                                guard !subs.isEmpty else { return }
                                Haptics.tap()
                                onOpenSubs(c)
                            }
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
            .frame(height: 92)
            .opacity(dimmed ? 0.35 : 1)
            .onAppear {
                if let selectedId { proxy.scrollTo(selectedId, anchor: .center) }
            }
        }
    }
}

struct CategoryTile: View {
    let category: Category
    var subtitle: String?
    var hasSubs: Bool
    var selected: Bool

    var body: some View {
        let color = Theme.category(category.colorHex)
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Text(category.icon)
                    .font(.system(size: 26))
                    .frame(width: 56, height: 56)
                    .background(color.opacity(selected ? 0.32 : 0.12),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(selected ? color : .clear, lineWidth: 2))
                if hasSubs {
                    Circle().fill(selected ? color : Theme.textTertiary)
                        .frame(width: 6, height: 6)
                        .offset(x: -6, y: 6)
                }
            }
            Text(subtitle ?? category.name)
                .font(.system(size: 11, weight: selected ? .bold : .medium))
                .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .frame(width: 68)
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
                    Text(parent.name).font(.headline)
                    Text("Pick a sub-category (optional)").font(.caption).foregroundStyle(Theme.textSecondary)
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
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 36, height: 36)
                    .background(Theme.blue, in: Circle())
                    .rotationEffect(.degrees(spin))
            }
            .buttonStyle(PressableStyle())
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
                Text(title.uppercased()).font(.caption2.weight(.bold)).tracking(1).foregroundStyle(Theme.textSecondary)
                HStack(spacing: 6) {
                    Image(systemName: acct?.kind.symbol ?? "questionmark").foregroundStyle(Theme.blue)
                    Text(acct?.name ?? "Choose").font(.subheadline.weight(.semibold)).lineLimit(1)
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

// MARK: - Meta bar (date · account · note)

/// One segment of the full-width meta bar: icon and title, centred.
struct MetaSegment: View {
    let symbol: String
    let title: String
    var dimmed = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(dimmed ? Theme.textSecondary : Theme.textPrimary)
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(dimmed ? Theme.textSecondary : Theme.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 44)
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
                        Rectangle().fill(Theme.separator).frame(width: 1, height: 22)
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
                Button("Done") { dismiss() }.font(.headline)
            }
            DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: [.date])
                .datePickerStyle(.graphical)
        }
        .padding(20)
    }
}

// MARK: - For selector (Me · Person · Company · Lent · Split)

struct ForSelector: View {
    let selected: ForWhom
    let label: String?
    var namespace: Namespace.ID
    let onPick: (ForWhom) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ForWhom.allCases) { f in
                let isOn = f == selected
                Button {
                    Haptics.select()
                    onPick(f)
                } label: {
                    HStack(spacing: 4) {
                        if isOn { Image(systemName: f.symbol).font(.system(size: 10, weight: .bold)) }
                        Text(isOn ? (label ?? f.title) : f.title)
                            .font(.system(size: 13, weight: isOn ? .bold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isOn ? Color.black : Theme.color(for: f).opacity(0.75))
                    .padding(.horizontal, isOn ? 12 : 6)
                    .frame(maxWidth: isOn ? nil : .infinity)
                    .frame(height: 34)
                    .background {
                        if isOn {
                            Capsule().fill(Theme.color(for: f))
                                .matchedGeometryEffect(id: "for", in: namespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("For \(f.title)")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.color(for: selected).opacity(selected == .me ? 0.08 : 0.5)))
        .animation(Theme.Motion.spring, value: selected)
        .animation(Theme.Motion.spring, value: label)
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

    private let keyHeight: CGFloat = 54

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
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow { digit(7); digit(8); digit(9); backspaceKey }
                GridRow { digit(4); digit(5); digit(6); key(Text("00"), .doubleZero, label: "Double zero") }
                GridRow { digit(1); digit(2); digit(3); key(Text("."), .dot, label: "Decimal point") }
                GridRow {
                    digit(0).gridCellColumns(2)
                    saveKey.gridCellColumns(2)
                }
            }
        }
        .animation(Theme.Motion.spring, value: showOperators)
    }

    private func digit(_ n: Int) -> some View {
        key(Text("\(n)"), .digit(n), label: "\(n)")
    }

    private func keyFace<L: View>(_ content: L) -> some View {
        content
            .font(Theme.Font.amount(26, weight: .medium))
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
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(Theme.elevated, in: Capsule())
        }
        .buttonStyle(KeyStyle())
        .accessibilityLabel(label)
    }

    private var saveKey: some View {
        Button(action: onSave) {
            VStack(spacing: 1) {
                Text(saveTitle).font(.system(size: 18, weight: .bold, design: .rounded))
                Text(saveSubtitle).font(.system(size: 11, weight: .semibold)).lineLimit(1).opacity(0.75)
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .frame(height: keyHeight)
            .background(saveTint.opacity(canSave ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .animation(Theme.Motion.spring, value: saveTint)
        }
        .buttonStyle(KeyStyle(scale: 0.95))
        .accessibilityLabel("\(saveTitle), \(saveSubtitle)")
        .accessibilityIdentifier("saveButton")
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
            Image(systemName: "plus.forwardslash.minus")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isOn ? Color.black : Theme.textPrimary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(isOn ? Color.white : Theme.elevated))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(KeyStyle(scale: 0.9))
        .accessibilityLabel("Calculator")
        .accessibilityValue(isOn ? "On" : "Off")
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
