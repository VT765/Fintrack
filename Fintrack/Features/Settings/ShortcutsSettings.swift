import SwiftUI

/// One page for hands-free entry: Siri phrases and the Back Tap shortcut.
struct ShortcutsSettings: View {
    @Environment(\.openURL) private var openURL
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Siri", systemImage: "waveform").font(.headline)
                    Text("Works right away — no setup. Say:")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    phrase("Hey Siri, add expense in Fintrack")
                    phrase("Hey Siri, add Food expense in Fintrack")
                    phrase("Hey Siri, open Fintrack keypad")
                    Text("Siri asks “How much?”, then saves it for you with your last account and category. Pinned tags are added too.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(.vertical, 6)
            }

            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Back Tap", systemImage: "hand.tap").font(.headline)
                    Text("Double-tap the back of your iPhone to open the Add keypad from anywhere. iOS lets only you switch it on, in two short steps:")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    step(1, "Make the shortcut",
                         "Open Shortcuts, tap +, search “Fintrack” and pick “Open Fintrack Keypad”. Tap Done.")
                    step(2, "Turn on Back Tap",
                         "Open Settings → Accessibility → Touch → Back Tap → Double Tap, and choose the shortcut you just made.")
                }
                .padding(.vertical, 6)

                Button {
                    guard let url = URL(string: "shortcuts://create-shortcut") else { return }
                    openURL(url)
                } label: {
                    Label("Open Shortcuts", systemImage: "square.on.square")
                }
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
                Text("“Open Settings” opens Fintrack's page in Settings; go back one level to reach Accessibility. You can also put “Open Fintrack Keypad” on the Action button or Control Center.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Siri & Back Tap")
    }

    private func phrase(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "quote.opening").font(.caption).foregroundStyle(Theme.textTertiary)
            Text(text).font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func step(_ n: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .frame(width: 26, height: 26)
                .background(Color.white, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
