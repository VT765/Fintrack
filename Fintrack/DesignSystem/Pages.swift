import SwiftUI

// How pages, lists and sheets are put together.

// MARK: - Lists

extension View {
    /// Square, hairline rows straight on the ground, in place of the system's rounded grey cards.
    func boxList(margin: CGFloat = Theme.Space.l) -> some View {
        listStyle(.grouped)
            .listSectionSpacing(26)
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .scrollContentBackground(.hidden)
    }

    /// A row in a `boxList()`: no fill, a hairline under it.
    func boxRow(vertical: CGFloat = 12) -> some View {
        listRowInsets(EdgeInsets(top: vertical, leading: 0, bottom: vertical, trailing: 0))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear.overlay(alignment: .bottom) { Theme.separator.frame(height: 1) })
    }

    /// A row that is its own box or picture, with nothing drawn round it.
    func bareRow(bottom: CGFloat = 0) -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: bottom, trailing: 0))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    /// A bar pinned under a page for its main action. What scrolls behind it fades out.
    func actionBar<Bar: View>(shows: Bool = true, margin: CGFloat = Theme.Space.l, ground: Color = Theme.background,
                              @ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(ActionBar(shows: shows, margin: margin, ground: ground, bar: bar()))
    }

    /// Keeps a page that was opened inside a tab clear of the floating tab bar, so its last
    /// row can be scrolled above it. `PageList` and `actionBar` do this by themselves.
    func clearOfBar(_ on: Bool = true) -> some View { modifier(ClearOfBar(on: on)) }

    /// The heading over a section of rows.
    func boxHeader() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
    }
}

extension EnvironmentValues {
    /// How much the floating tab bar covers at the bottom; 0 where there is none, as in a sheet.
    /// The room a tab keeps for it reaches the tab's first page only, not the pages opened on top.
    @Entry var barRoom: CGFloat = 0
}

private struct ClearOfBar: ViewModifier {
    let on: Bool
    @Environment(\.barRoom) private var room
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: on ? room : 0) }
    }
}

private struct ActionBar<Bar: View>: ViewModifier {
    let shows: Bool
    let margin: CGFloat
    let ground: Color
    let bar: Bar
    @Environment(\.barRoom) private var room
    @State private var isOnScreen = false
    @State private var isCounted = false

    func body(content: Content) -> some View {
        content
            // The room is kept here, under the button, and not a second time by the page.
            .environment(\.barRoom, 0)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if shows { bar.padding(.horizontal, margin).padding(.top, 14).padding(.bottom, 8) }
                    Color.clear.frame(height: room)
                }
                .background {
                    if shows {
                        LinearGradient(stops: [.init(color: ground.opacity(0), location: 0), .init(color: ground, location: 0.25)],
                                       startPoint: .top, endPoint: .bottom)
                            .ignoresSafeArea(edges: .bottom)
                    }
                }
            }
            .onAppear { isOnScreen = true; count(shows && room > 0) }
            .onDisappear { isOnScreen = false; count(false) }
            .onChange(of: shows && room > 0) { _, pinned in count(pinned && isOnScreen) }
    }

    /// Tells the tab bar whether a button stands right over it.
    private func count(_ pinned: Bool) {
        guard pinned != isCounted else { return }
        isCounted = pinned
        AppRouter.shared.pinnedBars += pinned ? 1 : -1
    }
}

/// A page of rows (Settings and everything under it).
struct PageList<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        List { Group { content }.boxRow() }
            .boxList()
            .contentMargins(.top, 10, for: .scrollContent)
            .clearOfBar()
            .background(Theme.background)
    }
}

extension Section where Parent == BoxHeading, Content: View, Footer == EmptyView {
    /// `Section(caps: "Data") { … }`: rows under a heading in spaced capitals.
    init(caps title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { BoxHeading(title: title) })
    }
}

/// A row that opens to show the rows under it, with the same small grey arrow as a row
/// that leads to a page. (A `DisclosureGroup` in a list always gets the system's white
/// one.) The rows it opens go right after it: `if isOpen { … }`.
struct OpeningRow<Label: View>: View {
    @Binding var isOpen: Bool
    @ViewBuilder var label: Label
    @Environment(\.editMode) private var editMode

    var body: some View {
        // While rows are being reordered, a drag handle takes the arrow's place.
        let reordering = editMode?.wrappedValue.isEditing == true
        Button {
            Haptics.select()
            withAnimation(Theme.Motion.spring) { isOpen.toggle() }
        } label: {
            HStack(spacing: 12) {
                label
                Spacer(minLength: 0)
                if !reordering {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(reordering)
        .accessibilityValue(isOpen ? "Open" : "Closed")
    }
}

struct BoxHeading: View {
    let title: String
    var trailing: String? = nil
    var body: some View { SectionHeader(title: title, trailing: trailing).boxHeader() }
}

/// The explanation under a section.
struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(Theme.textTertiary)
            .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0))
    }
}

// MARK: - Top bar

extension ToolbarContent {
    /// Without the round glass that newer versions of iOS put behind bar buttons: ours
    /// draw their own square.
    @ToolbarContentBuilder func bare() -> some ToolbarContent {
        if #available(iOS 26, *) { sharedBackgroundVisibility(.hidden) } else { self }
    }
}

/// A square button at the top of a page.
struct BarButton: ToolbarContent {
    let symbol: String
    let label: String
    var on = false
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                Haptics.select()
                action()
            } label: {
                BoxIcon(symbol: symbol, on: on)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(label)
        }
        .bare()
    }
}

/// Starts and ends reordering, in the same square as the other bar buttons.
struct ReorderButton: ToolbarContent {
    @Binding var mode: EditMode

    var body: some ToolbarContent {
        BarButton(symbol: mode.isEditing ? "checkmark" : "arrow.up.arrow.down",
                  label: mode.isEditing ? "Done reordering" : "Reorder", on: mode.isEditing) {
            withAnimation(Theme.Motion.spring) { mode = mode.isEditing ? .inactive : .active }
        }
    }
}

// MARK: - Sheets

/// A sheet: a serif title with a close button, what it holds, and its one main action
/// at the bottom, where a thumb reaches it.
struct SheetPage<Content: View, Extra: View>: View {
    let title: String
    var action: String? = nil
    var enabled = true
    /// What stands in the way of the action, said right above it.
    var problem: String? = nil
    var ground: Color = Theme.surface
    var perform: () -> Void = {}
    @ViewBuilder var content: Content
    /// A quieter control beside the close button (Reset).
    @ViewBuilder var extra: Extra

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(title.lowercased())
                    .font(Theme.Font.title(.title2))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                extra
                Button { dismiss() } label: { BoxIcon(symbol: "xmark") }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Close")
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 14)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .actionBar(margin: action == nil ? 0 : 20, ground: action == nil ? .clear : ground) {
            if let action {
                VStack(alignment: .leading, spacing: 10) {
                    if let problem {
                        Text(problem).font(.footnote.weight(.medium)).foregroundStyle(Theme.danger).transition(.opacity)
                    }
                    MainButton(title: action, action: perform).disabled(!enabled)
                }
                .animation(Theme.Motion.snappy, value: problem)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        // Styles don't reach a sheet from the screen that opens it. The tab bar's room does, but there is no bar.
        .toggleStyle(BoxSwitchStyle())
        .environment(\.barRoom, 0)
        .presentationBackground(ground)
        // Square corners only take effect on a sheet that names its heights.
        .presentationDetents([.large])
        .presentationCornerRadius(0)
    }
}

extension SheetPage where Extra == EmptyView {
    init(title: String, action: String? = nil, enabled: Bool = true, problem: String? = nil,
         ground: Color = Theme.surface, perform: @escaping () -> Void = {}, @ViewBuilder content: () -> Content) {
        self.init(title: title, action: action, enabled: enabled, problem: problem, ground: ground,
                  perform: perform, content: content) { EmptyView() }
    }
}

/// The rows of a sheet: fields of a form, or a list to pick from. A `List`, because a
/// `Form` always rounds the corners of its sections and would clip square rows.
struct SheetForm<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        List { Group { content }.boxRow(vertical: 13) }
            .boxList(margin: 20)
            .contentMargins(.top, 6, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
    }
}

/// A name, or anything else typed, in a box with its edge lit while it is being typed in.
struct FieldBox: View {
    let prompt: String
    @Binding var text: String
    var symbol: String? = nil
    var font: Font = .body
    /// Opens the keyboard as soon as it appears.
    var startsFocused = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            if let symbol { Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Theme.textSecondary) }
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Theme.textTertiary)).font(font).focused($focused)
            if !text.isEmpty, focused {
                Button { text = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle().inset(by: -7))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear text")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(Theme.background)
        .overlay(Rectangle().strokeBorder(focused ? Theme.textPrimary : Theme.outline).allowsHitTesting(false))
        .animation(Theme.Motion.fade, value: focused)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { if startsFocused { focused = true } }
    }
}
