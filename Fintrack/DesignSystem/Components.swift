import SwiftUI
import SwiftData

// MARK: - Amount text

struct AmountText: View {
    let paise: Paise
    var sign: Money.SignStyle = .none
    var size: CGFloat = 17
    var weight: Font.Weight = .semibold
    var color: Color = Theme.textPrimary
    var compact = false
    /// The one big amount of a screen, in serif.
    var hero = false
    /// What I have or earn: balances, totals, income. Privacy mode hides these amounts;
    /// spending and dues stay visible.
    var isPrivate = false
    @AppStorage("privacyMode") private var privacy = false
    @ScaledMetric(relativeTo: .body) private var hundred: CGFloat = 100

    /// Grows with the user's text size, but never shrinks, and leaves room for the words beside it.
    private var points: CGFloat { size * min(max(hundred / 100, 1), hero ? 1.25 : 1.4) }

    var body: some View {
        let hidden = isPrivate && privacy
        let amount = compact ? Money.compact(paise) : Money.format(paise, sign: sign)
        Text(hidden ? Money.hiddenText : amount)
            .font(hero ? Theme.Font.hero(points) : Theme.Font.amount(points, weight: weight))
            .foregroundStyle(color)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(paise)))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // Shrinks to fit a width only. Without this, a row that is a hair too low makes it smaller too.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(hidden ? "Hidden amount" : amount)
    }
}

extension Money {
    static let hiddenText = "₹•••"
    /// A private amount inside a sentence ("Opening balance ₹400"), hidden in privacy mode.
    /// For an amount on its own, use `AmountText` with `isPrivate`.
    static func text(_ paise: Paise, hidden: Bool) -> String { hidden ? hiddenText : format(paise) }
}

// MARK: - Boxes

/// A flat box with a hairline edge.
struct Card<Content: View>: View {
    var padding: CGFloat = Theme.Space.l
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .overlay(Rectangle().strokeBorder(Theme.separator).allowsHitTesting(false))
    }
}

/// Numbers side by side at the foot of a card, hairlines between them: the amount and
/// what it is, with a dot when it is one of the parts of the bar above.
struct StatRow: View {
    struct Stat: Identifiable {
        let title: String
        let value: Paise
        var tone: Tone? = nil
        var color: Color = Theme.textPrimary
        var isPrivate = false
        var id: String { title }
    }

    let stats: [Stat]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(stats) { s in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        if let tone = s.tone { Circle().fill(tone.color).frame(width: 8, height: 8) }
                        AmountText(paise: s.value, size: 17, weight: .bold, color: s.color, isPrivate: s.isPrivate)
                            // Three of these share the width. Larger, and the longest would come out smallest.
                            .fitsBox(.xLarge)
                    }
                    Text(s.title).font(.caption).foregroundStyle(Theme.textSecondary)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        .fitsBox(.xxxLarge)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .leading) {
                    if s.id != stats.first?.id { Theme.separator.frame(width: 1) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { Theme.separator.frame(height: 1) }
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(configuration.isPressed ? Theme.Motion.press : Theme.Motion.fade, value: configuration.isPressed)
    }
}

/// A square icon button. It looks 38 points wide and can be hit over 46.
struct BoxIcon: View {
    let symbol: String
    var tint: Color = Theme.textPrimary
    var edge: Color = Theme.outline
    /// Filled in: what the button does is switched on.
    var on = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(on ? Tone.main.label : tint)
            .frame(width: 38, height: 38)
            .background(on ? Tone.main.color : .clear)
            .overlay(Rectangle().strokeBorder(on ? Tone.main.color : edge))
            .contentShape(Rectangle().inset(by: -4))
    }
}

// MARK: - Icons

/// A category's line icon on a soft tile. Grey, except in Insights.
struct CategoryBadge: View {
    let icon: String
    var size: CGFloat = 40
    var tone: Tone = .neutral

    var body: some View {
        CategoryGlyph(icon: icon, tint: tone.color, size: size * 0.46)
            .frame(width: size, height: size)
            .background(tone.tile)
    }
}

/// The same tile for things that aren't categories (transfers, repayments, accounts).
struct SymbolBadge: View {
    let symbol: String
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.4, weight: .medium))
            .foregroundStyle(Tone.neutral.color)
            .frame(width: size, height: size)
            .background(Tone.neutral.tile)
    }
}

/// The line icon in front of a row in Settings.
struct RowIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .regular))
            .foregroundStyle(Theme.textSecondary)
            .frame(width: 30)
    }
}

/// `Label("Accounts", symbol: "creditcard")`: a settings row with its icon.
extension Label where Title == Text, Icon == RowIcon {
    init(_ title: String, symbol: String) {
        self.init { Text(title).foregroundStyle(Theme.textPrimary) } icon: { RowIcon(symbol: symbol) }
    }
}

/// One step of a setup guide.
struct GuideStep: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 26, height: 26)
                .background(Tone.neutral.tile)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Headings

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).caps(.caption)
                .foregroundStyle(Theme.textSecondary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let trailing {
                Text(trailing).font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
            }
        }
        .textCase(nil)
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Engraving(color: Theme.textPrimary.opacity(0.4))
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .light))
                    .frame(width: 58, height: 58)
                    .background(Theme.background, in: Circle())
            }
            .frame(width: 132, height: 132)
            .padding(.bottom, 6)
            Text(title.lowercased()).font(Theme.Font.title(.title2))
            Text(message).font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Bars

/// The parts of one amount as a single bar. The numbers are always written next
/// to it, so it is hidden from VoiceOver.
struct SplitBar: View {
    struct Part: Equatable {
        let value: Paise
        let tone: Tone
    }

    let parts: [Part]
    var height: CGFloat = 10

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        let total = max(parts.reduce(0) { $0 + max($1.value, 0) }, 1)
        let last = parts.lastIndex { $0.value > 0 }
        GeometryReader { geo in
            let gap: CGFloat = 2
            let room = geo.size.width - gap * CGFloat(max(parts.count { $0.value > 0 } - 1, 0))
            HStack(spacing: 0) {
                ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
                    part.tone.color
                        .frame(width: part.value > 0 ? max(3, room * CGFloat(part.value) / CGFloat(total)) : 0)
                        .padding(.trailing, part.value > 0 && i != last ? gap : 0)
                }
            }
            .frame(width: geo.size.width, alignment: .leading)
            .mask(alignment: .leading) { Rectangle().frame(width: grown ? geo.size.width : 0) }
        }
        .frame(height: height)
        .background(Theme.elevated)
        .clipped()
        .animation(reduceMotion ? nil : Theme.Motion.grow, value: parts)
        .onAppear {
            guard !grown else { return }
            withAnimation(reduceMotion ? nil : Theme.Motion.grow) { grown = true }
        }
        .accessibilityHidden(true)
    }
}

/// One value as a thin bar against the largest in its list, for ranked rows.
struct RankBar: View {
    /// 0…1 of the largest value in the list.
    let share: Double
    let tone: Tone
    var height: CGFloat = 4

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        GeometryReader { geo in
            tone.color.frame(width: grown ? max(height, geo.size.width * min(max(share, 0), 1)) : 0)
        }
        .frame(height: height)
        .background(Theme.elevated)
        .animation(reduceMotion ? nil : Theme.Motion.grow, value: share)
        .onFirstSight { withAnimation(reduceMotion ? nil : Theme.Motion.grow) { grown = true } }
        .accessibilityHidden(true)
    }
}

/// What paying for someone means, in small: a way back, or a gift.
struct ModeKey: View {
    let paysBack: Bool
    var body: some View {
        let mode: ShareMode = paysBack ? .paysBack : .treat
        HStack(spacing: 5) {
            Image(systemName: mode.symbol).font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
            Text(mode.title).font(.caption.weight(.medium)).lineLimit(1)
        }
        .foregroundStyle(Theme.textSecondary)
    }
}

/// Hides what I have and what I earn, everywhere in the app.
struct PrivacyToggle: View {
    var tint: Color = Theme.textPrimary
    var edge: Color = Theme.outline
    @AppStorage("privacyMode") private var privacy = false

    var body: some View {
        Button {
            Haptics.select()
            withAnimation(Theme.Motion.spring) { privacy.toggle() }
        } label: {
            BoxIcon(symbol: privacy ? "eye.slash" : "eye", tint: tint, edge: edge)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(privacy ? "Show balances and income" : "Hide balances and income")
    }
}

// MARK: - Shared behaviour

extension View {
    /// The cards of a screen rise into place, one after the other, the first time
    /// it opens. Coming back to a tab doesn't replay it.
    func arrives(_ order: Int) -> some View { modifier(Arrival(order: order)) }

    /// Runs once, when the view first scrolls into sight, so a chart further down
    /// draws itself in front of the reader and not before they get there.
    func onFirstSight(_ action: @escaping () -> Void) -> some View { modifier(FirstSight(action: action)) }
}

private struct Arrival: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var here = false

    func body(content: Content) -> some View {
        content
            .opacity(here ? 1 : 0)
            .offset(y: here || reduceMotion ? 0 : 20)
            .onAppear {
                guard !here else { return }
                withAnimation(reduceMotion ? Theme.Motion.fade : .smooth(duration: 0.5).delay(Double(order) * 0.055)) { here = true }
            }
    }
}

private struct FirstSight: ViewModifier {
    let action: () -> Void
    @State private var seen = false

    func body(content: Content) -> some View {
        content.onScrollVisibilityChange(threshold: 0.3) { visible in
            guard visible, !seen else { return }
            seen = true
            action()
        }
    }
}

// MARK: - Toast with Undo

@Observable
final class ToastCenter {
    struct Toast: Identifiable, Equatable {
        let id = UUID()
        let message: String
        let symbol: String
        let actionTitle: String?
        static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }

        /// Removed or wrong is red, anything else white.
        var tone: Tone {
            symbol.hasPrefix("trash") || symbol.hasPrefix("exclamation") || symbol.hasPrefix("xmark") ? .danger : .main
        }
    }

    private(set) var current: Toast?
    private var action: (() -> Void)?
    private var dismissTask: Task<Void, Never>?

    func show(_ message: String, symbol: String = "checkmark", actionTitle: String? = nil,
              action: (() -> Void)? = nil) {
        dismissTask?.cancel()
        self.action = action
        withAnimation(Theme.Motion.spring) {
            current = Toast(message: message, symbol: symbol, actionTitle: actionTitle)
        }
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func performAction() {
        action?()
        dismiss()
    }

    func dismiss() {
        withAnimation(Theme.Motion.spring) { current = nil }
        action = nil
    }
}

/// A box over the tab bar: a solid square with what happened, the message, and the way back.
struct ToastView: View {
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let toast = toasts.current {
            HStack(spacing: 12) {
                ToastIcon(symbol: toast.symbol, tone: toast.tone)
                Text(toast.message).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Spacer(minLength: 8)
                if let title = toast.actionTitle {
                    Button {
                        Haptics.tap()
                        toasts.performAction()
                    } label: {
                        Text(title).caps(.caption, weight: .bold).foregroundStyle(Theme.accent)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            // As tall as its tallest part. Without this the icon's square grows to the whole screen.
            .fixedSize(horizontal: false, vertical: true)
            .background(Theme.raised)
            .overlay(Rectangle().strokeBorder(Theme.separator).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
            .padding(.horizontal, 16)
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            .id(toast.id)
        }
    }
}

/// The toast's symbol, which lands with a small bounce.
private struct ToastIcon: View {
    let symbol: String
    let tone: Tone
    @State private var landed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(tone.label)
            .symbolEffect(.bounce, value: landed)
            .frame(width: 48)
            .frame(minHeight: 48, maxHeight: .infinity)
            .background(tone.color)
            .onAppear { landed = true }
    }
}

// MARK: - Lookups

/// Dictionary lookups built from @Query results so rows can resolve ids fast.
struct Lookup {
    var accounts: [UUID: Account] = [:]
    var categories: [UUID: Category] = [:]
    var people: [UUID: Person] = [:]
    var groups: [UUID: PeopleGroup] = [:]
    var tags: [UUID: Tag] = [:]

    init(accounts: [Account], categories: [Category], people: [Person],
         groups: [PeopleGroup] = [], tags: [Tag] = []) {
        self.accounts = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.categories = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.people = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.groups = Dictionary(groups.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.tags = Dictionary(tags.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// The top-level category for a (sub)category id.
    func root(_ id: UUID?) -> Category? {
        guard let id, let c = categories[id] else { return nil }
        if let p = c.parentId, let parent = categories[p] { return parent }
        return c
    }

    /// Whether paying for this person normally comes back: their own setting,
    /// else their group's default, else yes.
    func defaultMode(for personId: UUID) -> ShareMode {
        guard let p = people[personId] else { return .paysBack }
        let paysBack = p.paysBackOverride ?? p.groupId.flatMap { groups[$0]?.paysBackByDefault } ?? true
        return paysBack ? .paysBack : .treat
    }

    func tagNames(_ ids: [UUID]) -> [String] {
        ids.compactMap { tags[$0]?.name }.map { "#\($0)" }
    }

    func title(for entry: Entry) -> String {
        switch entry.kind {
        case .transfer:
            return "Transfer"
        case .writeOff:
            return "Closed · \(entry.personId.flatMap { people[$0]?.name } ?? "balance")"
        case .credit where entry.creditType == .repayment:
            return "Received back"
        default:
            guard let id = entry.categoryId, let c = categories[id] else { return entry.kind == .credit ? "Income" : "Expense" }
            return c.name
        }
    }

    /// A short label for who the entry was for (or where money came from).
    func tag(for entry: Entry) -> String? {
        switch entry.kind {
        case .transfer:
            let from = accounts[entry.accountId]?.name ?? "?"
            let to = entry.toAccountId.flatMap { accounts[$0]?.name } ?? "?"
            return "\(from) → \(to)"
        case .credit:
            if entry.creditType == .repayment, let p = entry.personId.flatMap({ people[$0] }) {
                return "From \(p.name)"
            }
            return nil
        case .writeOff:
            return nil
        case .debit:
            let others = entry.shares.filter { $0.personId != nil }
            guard !others.isEmpty else { return nil }
            if entry.shares.count == 1, let s = others.first, let pid = s.personId {
                let name = people[pid]?.name ?? "Someone"
                return s.mode == .treat ? "For \(name)" : "\(name) · pays back"
            }
            return "Split \(entry.shares.count)"
        }
    }
}

extension Date {
    var dayTitle: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "Today" }
        if cal.isDateInYesterday(self) { return "Yesterday" }
        if cal.isDate(self, equalTo: .now, toGranularity: .year) {
            return formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
        return formatted(.dateTime.day().month(.abbreviated).year())
    }
}
