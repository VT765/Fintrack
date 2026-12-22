import SwiftUI
import SwiftData
import PhotosUI

struct ProfileScreen: View {
    @Query(filter: #Predicate<Account> { $0.archivedAt == nil }, sort: \Account.sortOrder) private var accounts: [Account]
    @Query(filter: #Predicate<Entry> { $0.deletedAt == nil }) private var entries: [Entry]

    @AppStorage("profileName") private var name = ""
    @AppStorage("profilePhoto") private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var editingName = false

    var body: some View {
        let ledger = entries.ledger
        // "No account" holds entries still to sort: shown only when it has some,
        // and never counted in the total.
        let used = Set(ledger.map(\.accountId))
        let shown = accounts.filter { $0.kind != .unassigned || used.contains($0.id) }
        let balances = shown.map { ($0, Ledger.balance(account: $0.id, opening: $0.openingBalance, entries: ledger)) }
        let total = balances.filter { $0.0.kind != .unassigned }.reduce(0) { $0 + $1.1 }

        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    header.arrives(0)
                    BalanceCard(total: total, count: shown.filter { $0.kind != .unassigned }.count).arrives(1)
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader(title: "Accounts", trailing: "\(shown.filter { $0.kind != .unassigned }.count)")
                            .padding(.bottom, 8)
                        ForEach(balances, id: \.0.id) { account, balance in
                            NavigationLink {
                                HistoryList(title: account.name, fixedAccountId: account.id)
                            } label: {
                                AccountRow(account: account, balance: balance)
                            }
                            .buttonStyle(PressableStyle())
                        }
                        NavigationLink { AccountsSettings() } label: { Text("Manage accounts") }
                            .buttonStyle(OutlineStyle())
                            .padding(.top, 18)
                    }
                    .arrives(2)
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsScreen() } label: { BoxIcon(symbol: "gearshape") }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Settings")
                }
                .bare()
            }
            .alert("Your name", isPresented: $editingName) {
                TextField("Name", text: $name)
                Button("Done") {}
            }
            .onChange(of: photoItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self),
                       let img = UIImage(data: data),
                       let small = img.preparingThumbnail(of: CGSize(width: 300, height: 300))?.jpegData(compressionQuality: 0.8) {
                        photoData = small
                    }
                }
            }
        }
    }

    private var header: some View {
        let photo = ProfilePhoto(photoData: photoData, initials: initials)
        return VStack(spacing: 12) {
            PhotosPicker(selection: $photoItem, matching: .images) { photo }
                .accessibilityLabel("Change photo")
            Button { editingName = true } label: {
                HStack(spacing: 8) {
                    Text(name.isEmpty ? "add your name" : name)
                        .font(Theme.Font.title(.title2))
                        .foregroundStyle(name.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                    Image(systemName: "pencil").font(.system(size: 14, weight: .regular)).foregroundStyle(Theme.edit)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("Edits your name")
        }
        .frame(maxWidth: .infinity)
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }
        return parts.isEmpty ? "F" : parts.joined().uppercased()
    }
}

/// The total of all accounts. The eye hides it, every balance, and income.
private struct BalanceCard: View {
    let total: Paise
    let count: Int

    var body: some View {
        let ink = Tone.main.label
        HeroCard(tone: .main, rosette: 226) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Total balance").caps(.caption)
                    Spacer()
                    PrivacyToggle(tint: ink, edge: ink.opacity(0.35)).background(Tone.main.color)
                }
                AmountText(paise: total, size: 42, color: ink, hero: true, isPrivate: true).padding(.top, 14)
                Text("Across \(count) account\(count == 1 ? "" : "s")").font(.footnote.weight(.semibold)).padding(.top, 4)
            }
            .padding(18)
        }
    }
}

struct AccountRow: View {
    let account: Account
    let balance: Paise
    @AppStorage("privacyMode") private var privacy = false

    var body: some View {
        HStack(spacing: 14) {
            SymbolBadge(symbol: account.kind.symbol, size: 42)
            VStack(alignment: .leading, spacing: 4) {
                Text(account.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(account.kind.title).caps().foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            // Its color would still give away an account below zero.
            AmountText(paise: balance, size: 17, weight: .bold,
                       color: balance < 0 && !privacy ? Theme.attention : Theme.textPrimary, isPrivate: true)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textTertiary)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Theme.separator.frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

/// The round profile photo (or initials) with a camera badge. Its own view so the
/// photo picker's label closure only captures plain values.
private struct ProfilePhoto: View {
    let photoData: Data?
    let initials: String

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let photoData, let img = UIImage(data: photoData) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Text(initials)
                        .font(Theme.Font.hero(30))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.raised)
                }
            }
            .frame(width: 80, height: 80)
            .clipShape(Circle())
            .padding(5)
            .overlay(Circle().strokeBorder(Theme.outline))
            Image(systemName: "camera")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 26, height: 26)
                .background(Theme.elevated)
                .overlay(Rectangle().strokeBorder(Theme.outline))
        }
    }
}
