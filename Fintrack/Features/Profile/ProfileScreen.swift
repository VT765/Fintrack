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
                VStack(spacing: 22) {
                    header
                    netWorth(total, count: shown.filter { $0.kind != .unassigned }.count)
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Accounts", trailing: "\(shown.filter { $0.kind != .unassigned }.count)")
                        ForEach(balances, id: \.0.id) { account, balance in
                            NavigationLink {
                                HistoryList(title: account.name, fixedAccountId: account.id)
                            } label: {
                                AccountCard(account: account, balance: balance)
                            }
                            .buttonStyle(PressableStyle(scale: 0.98))
                        }
                        NavigationLink {
                            AccountsSettings()
                        } label: {
                            Label("Manage accounts", systemImage: "plus.circle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsScreen() } label: { Image(systemName: "gearshape.fill") }
                        .accessibilityLabel("Settings")
                }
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
        return HStack(spacing: 16) {
            PhotosPicker(selection: $photoItem, matching: .images) { photo }
            .accessibilityLabel("Change photo")
            Button { editingName = true } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name.isEmpty ? "Add your name" : name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(name.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                    Text("Tap to edit").font(.caption).foregroundStyle(Theme.textTertiary)
                }
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }
        return parts.isEmpty ? "F" : parts.joined().uppercased()
    }

    private func netWorth(_ total: Paise, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Total balance").font(.subheadline.weight(.medium)).foregroundStyle(.black.opacity(0.6))
            AmountText(paise: total, size: 38, weight: .bold, color: .black)
            Text("Across \(count) account\(count == 1 ? "" : "s")").font(.caption.weight(.semibold)).foregroundStyle(.black.opacity(0.55))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        .overlay(alignment: .topTrailing) {
            LogoMark(color: .black).frame(width: 90).opacity(0.10).offset(x: -6, y: 4)
        }
    }
}

struct AccountCard: View {
    let account: Account
    let balance: Paise

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: account.kind.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(account.kind.title).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            AmountText(paise: balance, size: 17, weight: .bold, color: balance < 0 ? Theme.red : Theme.textPrimary)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.textTertiary)
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
    }

    private var tint: Color {
        switch account.kind {
        case .cash: Theme.green
        case .bank: Theme.blue
        case .upi: Theme.orange
        case .unassigned: Theme.textTertiary
        }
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
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.brandGradient)
                }
            }
            .frame(width: 76, height: 76)
            .clipShape(Circle())
            Image(systemName: "camera.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 26, height: 26)
                .background(Theme.coin, in: Circle())
                .overlay(Circle().strokeBorder(Theme.background, lineWidth: 3))
        }
    }
}
