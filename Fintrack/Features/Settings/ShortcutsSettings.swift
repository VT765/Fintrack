import SwiftUI
import AppIntents

/// One page for hands-free entry: Siri phrases and the Back Tap shortcut. Fintrack's actions are already in the Shortcuts app; this
/// page only says where to switch them on.
struct ShortcutsSettings: View {
    @Environment(\.openURL) private var openURL
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Siri", systemImage: "waveform").scaledFont(17, weight: .semibold)
                    Text("Works right away — no setup. Say:")
                        .scaledFont(15).foregroundStyle(Theme.textSecondary)
                    phrase("Hey Siri, add expense in Fintrack")
                    phrase("Hey Siri, add Food expense in Fintrack")
                    phrase("Hey Siri, open Fintrack keypad")
                    phrase("Hey Siri, add personal expense in Fintrack")
                    Text("“Add expense” asks only “How much?” and uses your last category. “Add personal expense” also asks the category, tag and note. Both save it for you with your last account; pinned tags are added too.")
                        .scaledFont(13).foregroundStyle(Theme.textSecondary)
                }
                .padding(.vertical, 6)
            }

            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Back Tap", systemImage: "hand.tap").scaledFont(17, weight: .semibold)
                    Text("Double-tap the back of your iPhone to add a personal expense from anywhere. It asks, one by one: Amount → Category → Tag → Note, and saves it as yours. iOS lets only you switch it on:")
                        .scaledFont(15).foregroundStyle(Theme.textSecondary)
                    step(1, "Add the shortcut",
                         "Tap “Fintrack in Shortcuts” below. Fintrack's actions are already there — tap “Add Personal Expense” so it's in your shortcuts.")
                    step(2, "Turn on Back Tap",
                         "Open Settings → Accessibility → Touch → Back Tap → Double Tap, and choose “Add Personal Expense”.")
                }
                .padding(.vertical, 6)

                ShortcutsLink()
                    .shortcutsLinkStyle(.automaticOutline)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                Button {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url)
                } label: {
                    Label("Open Settings", systemImage: "gear")
                }
                Button {
                    Haptics.success()
                    AppRouter.shared.openKeypad()
                    toasts.show("This is where Back Tap lands", symbol: "hand.tap.fill")
                } label: {
                    Label("Try it now", systemImage: "play.circle")
                }
            } footer: {
                Text("“Open Settings” opens Fintrack's page in Settings; go back one level to reach Accessibility. Prefer the full keypad? Choose “Open Fintrack Keypad” instead. Either one also works on the Action button or in Control Center.")
            }

        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Siri & Back Tap")
    }

    private func phrase(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "quote.opening").scaledFont(12).foregroundStyle(Theme.textTertiary)
            Text(text).scaledFont(15, weight: .semibold)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func step(_ n: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .scaledFont(14, weight: .heavy, design: .rounded)
                .foregroundStyle(.black)
                .frame(width: 26, height: 26)
                .background(Color.white, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).scaledFont(15, weight: .bold)
                Text(detail).scaledFont(13).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
