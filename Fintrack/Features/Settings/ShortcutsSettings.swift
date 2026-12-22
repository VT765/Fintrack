import SwiftUI
import AppIntents

/// One page for hands-free entry: Siri phrases and the Back Tap shortcut. Fintrack's actions are already in the Shortcuts app; this
/// page only says where to switch them on.
struct ShortcutsSettings: View {
    @Environment(\.openURL) private var openURL
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        PageList {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Siri", symbol: "waveform").font(.headline)
                    Text("Works right away — no setup. Say:")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    phrase("Hey Siri, add expense in Fintrack")
                    phrase("Hey Siri, add Food expense in Fintrack")
                    phrase("Hey Siri, open Fintrack keypad")
                    phrase("Hey Siri, add personal expense in Fintrack")
                    Text("“Add expense” asks only “How much?” and uses your last category. “Add personal expense” also asks the category, tag and note. Both save it for you with your last account; pinned tags are added too.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(.vertical, 6)
            }

            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Back Tap", symbol: "hand.tap").font(.headline)
                    Text("Double-tap the back of your iPhone to add a personal expense from anywhere. It asks, one by one: Amount → Category → Tag → Note, and saves it as yours. iOS lets only you switch it on:")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    GuideStep(number: 1, title: "Add the shortcut",
                         detail: "Tap “Fintrack in Shortcuts” below. Fintrack's actions are already there — tap “Add Personal Expense” so it's in your shortcuts.")
                    GuideStep(number: 2, title: "Turn on Back Tap",
                         detail: "Open Settings → Accessibility → Touch → Back Tap → Double Tap, and choose “Add Personal Expense”.")
                }
                .padding(.vertical, 6)

                ShortcutsLink()
                    .shortcutsLinkStyle(.automaticOutline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .bareRow()
                Button {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url)
                } label: {
                    Label("Open Settings", symbol: "gear")
                }
                Button {
                    Haptics.success()
                    AppRouter.shared.openKeypad()
                    toasts.show("This is where Back Tap lands", symbol: "hand.tap")
                } label: {
                    Label("Try it now", symbol: "play")
                }
            } footer: {
                Footnote("“Open Settings” opens Fintrack's page in Settings; go back one level to reach Accessibility. Prefer the full keypad? Choose “Open Fintrack Keypad” instead. Either one also works on the Action button or in Control Center.")
            }
        }
        .navigationTitle("Siri & Back Tap")
    }

    private func phrase(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "quote.opening").font(.caption).foregroundStyle(Theme.textTertiary)
            Text(text).font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tone.neutral.tile)
    }
}
