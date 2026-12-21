import SwiftUI
import SwiftData
import AppIntents

/// Settings → Bank SMS & email: how messages reach Fintrack, what happens to
/// them, a tester, the cards Fintrack has learned, and a log of every message.
struct BankSettings: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var context
    @Query(sort: \Account.sortOrder) private var accounts: [Account]

    private var inbox = BankInbox.shared
    @State private var autoLog = BankInbox.autoLog
    @State private var notify = BankInbox.notify
    @State private var learned = BankInbox.digitsToAccount
    @State private var testText = ""

    var body: some View {
        List {
            Section {
                Toggle(isOn: $autoLog) {
                    Label("Auto-log", systemImage: "bolt")
                }
                .onChange(of: autoLog) { BankInbox.autoLog = autoLog }
                Toggle(isOn: $notify) {
                    Label("“Review in Fintrack” alerts", systemImage: "bell.badge")
                }
                .onChange(of: notify) {
                    BankInbox.notify = notify
                    if notify { Task { _ = await BankPipeline.askForNotifications() } }
                }
            } footer: {
                Text("With auto-log on, a payment goes straight to History when Fintrack knows its account and it isn't a possible duplicate. Everything else waits under the bell on the Add screen.")
            }

            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Bank SMS", systemImage: "message").scaledFont(17, weight: .semibold)
                    step(1, "New automation",
                         "Open Shortcuts → Automation → + → Message. Under “Message Contains” type “Rs.”, choose “Run Immediately”, then Next. Banks word payments differently (“Sent”, “debited”, “Dr.”), but almost all write “Rs.”.")
                    step(2, "Add Fintrack's action",
                         "Pick “Add from Bank Message” (Fintrack). Message should show a blue “Shortcut Input” bubble. If it's empty, tap Message once and choose “Shortcut Input” in the row above the keyboard (don't type). Tap Done.")
                    step(3, "Once more for INR",
                         "Make a second automation the same way with “INR”, for banks that write amounts as “INR 500”. Fintrack ignores messages that aren't payments (OTPs, offers, reminders), so a wide trigger is fine.")
                }
                .padding(.vertical, 6)
            }

            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Bank email", systemImage: "envelope").scaledFont(17, weight: .semibold)
                    step(1, "New automation",
                         "Shortcuts → Automation → + → Email. Set “Sender” to your bank's alert address (for example alerts@hdfcbank.net), or “Subject Contains” to “transaction”. Choose “Run Immediately”, then Next.")
                    step(2, "Add Fintrack's action",
                         "Pick “Add from Bank Message” (Fintrack) and set Message to “Shortcut Input”, then tap it and choose the email's body. Tap Done.")
                    step(3, "One per bank",
                         "Repeat for each bank that emails you. The Mail app must have that inbox.")
                }
                .padding(.vertical, 6)

                Button {
                    guard let url = URL(string: "shortcuts://") else { return }
                    openURL(url)
                } label: {
                    Label("Open Shortcuts", systemImage: "square.on.square")
                }
                ShortcutsLink()
                    .shortcutsLinkStyle(.automaticOutline)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            } footer: {
                Text("iPhone apps can't read your messages or email, so Shortcuts hands each one to Fintrack. Nothing leaves your phone. OTPs, payment requests, reminders, balance alerts, failed payments and offers are ignored.")
            }

            Section("Message tester") {
                TextField("Paste a bank SMS or email", text: $testText, axis: .vertical)
                    .lineLimit(3...8)
                if !testText.isEmpty { testResult }
            }

            if !learned.isEmpty {
                Section {
                    ForEach(learned.keys.sorted(), id: \.self) { digits in
                        HStack {
                            Text("··\(digits)").font(.body.monospacedDigit().weight(.semibold))
                            Spacer()
                            Text(accountName(learned[digits])).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .onDelete { offsets in
                        let keys = learned.keys.sorted()
                        for i in offsets { learned[keys[i]] = nil }
                        BankInbox.digitsToAccount = learned
                    }
                } header: {
                    Text("Remembered cards")
                } footer: {
                    Text("Learned when you add a message. The next one from that card goes to the same account. Swipe to forget.")
                }
            }

            Section {
                if inbox.log.isEmpty {
                    Text("No messages yet").foregroundStyle(Theme.textTertiary)
                }
                ForEach(inbox.log) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.outcome).scaledFont(15, weight: .semibold)
                                .foregroundStyle(item.isSkip ? Theme.textSecondary : Theme.textPrimary)
                            Spacer()
                            Text(item.date, format: .relative(presentation: .named)).scaledFont(12).foregroundStyle(Theme.textTertiary)
                        }
                        Text(item.preview).scaledFont(12).foregroundStyle(Theme.textTertiary).lineLimit(2)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                HStack {
                    Text("Recent messages")
                    Spacer()
                    if !inbox.log.isEmpty {
                        Button("Clear") { inbox.clearLog() }.scaledFont(12, weight: .semibold).textCase(nil)
                    }
                }
            } footer: {
                Text("Every message the automation sent, and what Fintrack did with it. If a payment never showed up, look here.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Bank SMS & email")
        .onAppear {
            inbox.reload()
            learned = BankInbox.digitsToAccount
        }
        // Alerts are on by default; iOS asks only once, here where they're set up.
        .task { if notify { _ = await BankPipeline.askForNotifications() } }
    }

    // MARK: Tester

    @ViewBuilder private var testResult: some View {
        switch BankMessageParser.read(testText) {
        case .ignored(let why):
            Label("Ignored: \(why)", systemImage: "xmark.circle").foregroundStyle(Theme.textSecondary)
        case .payment(let m):
            let s = BankPipeline.suggest(for: m, in: context)
            VStack(alignment: .leading, spacing: 6) {
                row("Type", m.isCredit ? "Money in" : "Money out")
                row("Amount", Money.format(m.amount))
                row(m.isCredit ? "From" : "To", m.party ?? "—")
                row("Bank", [m.bank, m.accountDigits.map { "··\($0)" }].compactMap { $0 }.joined(separator: " "))
                row("Reference", m.reference ?? "—")
                row("Account", s.accountId.map { accountName($0.uuidString) } ?? "Not known: waits for review")
                if s.possibleDuplicate { row("Note", "Possible duplicate") }
                if inbox.hasSeen(m) { row("Note", "Already in Fintrack") }
            }
            .padding(.vertical, 4)
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value.isEmpty ? "—" : value).fontWeight(.semibold).multilineTextAlignment(.trailing)
        }
        .scaledFont(15)
    }

    private func accountName(_ id: String?) -> String {
        accounts.first { $0.id.uuidString == id }?.name ?? "Deleted account"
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
