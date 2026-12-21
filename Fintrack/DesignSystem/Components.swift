import SwiftUI
import SwiftData

// MARK: - Amount text (respects privacy mode)

struct AmountText: View {
    let paise: Paise
    var sign: Money.SignStyle = .none
    var size: CGFloat = 17
    var weight: Font.Weight = .semibold
    var color: Color = Theme.textPrimary
    var compact = false
    @AppStorage("privacyMode") private var privacy = false

    var body: some View {
        Text(privacy ? "₹•••" : (compact ? Money.compact(paise) : Money.format(paise, sign: sign)))
            .font(Theme.Font.amount(size, weight: weight))
            .foregroundStyle(color)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(paise)))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

// MARK: - Cards and chips

struct Card<Content: View>: View {
    var padding: CGFloat = Theme.Space.l
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous)
                .strokeBorder(Theme.separator))
    }
}

struct PillChip: View {
    let title: String
    var symbol: String? = nil
    var selected = false
    var tint: Color = Theme.accent
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.caption.weight(.bold)) }
                Text(title).font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(selected ? Color.black : Theme.textPrimary)
            .background(selected ? AnyShapeStyle(tint) : AnyShapeStyle(Theme.elevated), in: Capsule())
            .scaleEffect(selected ? 1.0 : 0.97)
            .animation(Theme.Motion.snappy, value: selected)
        }
        .buttonStyle(.plain)
    }
}

struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(Theme.Motion.snappy, value: configuration.isPressed)
    }
}

struct CategoryBadge: View {
    let icon: String
    let color: Int
    var size: CGFloat = 40
    var body: some View {
        Text(icon)
            .font(.system(size: size * 0.5))
            .frame(width: size, height: size)
            .background(Theme.category(color, opacity: 0.18), in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            if let trailing {
                Text(trailing).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Theme.brandGradient)
                .symbolEffect(.pulse, options: .repeating)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(maxWidth: .infinity)
    }
}

struct PrivacyToggle: View {
    @AppStorage("privacyMode") private var privacy = false
    var body: some View {
        Button {
            Haptics.select()
            withAnimation(Theme.Motion.spring) { privacy.toggle() }
        } label: {
            Image(systemName: privacy ? "eye.slash.fill" : "eye.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(privacy ? Theme.accent : Theme.textSecondary)
                .frame(width: 38, height: 38)
                .background(Theme.elevated, in: Circle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(privacy ? "Show amounts" : "Hide amounts")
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
    }

    private(set) var current: Toast?
    private var action: (() -> Void)?
    private var dismissTask: Task<Void, Never>?

    func show(_ message: String, symbol: String = "checkmark.circle.fill", actionTitle: String? = nil,
              action: (() -> Void)? = nil) {
        dismissTask?.cancel()
        self.action = action
        withAnimation(Theme.Motion.bouncy) {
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

struct ToastView: View {
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        if let toast = toasts.current {
            HStack(spacing: 10) {
                Image(systemName: toast.symbol).foregroundStyle(Theme.accent)
                Text(toast.message).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 8)
                if let title = toast.actionTitle {
                    Button(title) {
                        Haptics.tap()
                        toasts.performAction()
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Theme.raised, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.08)))
            .shadow(color: .black.opacity(0.5), radius: 20, y: 8)
            .padding(.horizontal, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
            .id(toast.id)
        }
    }
}

// MARK: - Lookups

/// Dictionary lookups built from @Query results so rows can resolve ids fast.
struct Lookup {
    var accounts: [UUID: Account] = [:]
    var categories: [UUID: Category] = [:]
    var people: [UUID: Person] = [:]

    init(accounts: [Account], categories: [Category], people: [Person]) {
        self.accounts = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.categories = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.people = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// The top-level category for a (sub)category id.
    func root(_ id: UUID?) -> Category? {
        guard let id, let c = categories[id] else { return nil }
        if let p = c.parentId, let parent = categories[p] { return parent }
        return c
    }

    func title(for entry: Entry) -> String {
        switch entry.kind {
        case .transfer:
            return "Transfer"
        case .credit where entry.creditType == .repayment:
            return "Received back"
        default:
            guard let id = entry.categoryId, let c = categories[id] else { return entry.kind == .credit ? "Income" : "Expense" }
            return c.name
        }
    }

    func tag(for entry: Entry) -> (String, Color)? {
        switch entry.kind {
        case .transfer:
            let from = accounts[entry.accountId]?.name ?? "?"
            let to = entry.toAccountId.flatMap { accounts[$0]?.name } ?? "?"
            return ("\(from) → \(to)", Theme.blue)
        case .credit:
            if entry.creditType == .repayment, let p = entry.personId.flatMap({ people[$0] }) {
                return ("From \(p.name)", Theme.green)
            }
            return nil
        case .debit:
            let name = entry.personId.flatMap { people[$0]?.name }
            switch entry.forWhom {
            case .person?: return ("For \(name ?? "someone")", Theme.lilac)
            case .company?: return (name ?? "Company", Theme.blue)
            case .lent?: return ("Lent · \(name ?? "")", Theme.orange)
            case .split?: return ("Split \(entry.shares.count)", Theme.orange)
            default: return nil
            }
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
