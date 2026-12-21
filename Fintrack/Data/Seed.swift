import Foundation
import SwiftData

/// First-launch data: three accounts and the Indian category pack.
enum Seed {
    static func runIfNeeded(_ context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<Account>())) ?? 0
        guard count == 0 else { return }

        let accounts = [
            Account(name: "Cash", kind: .cash, sortOrder: 0),
            Account(name: "HDFC Bank", kind: .bank, bankCode: "HDFC", sortOrder: 1),
            Account(name: "UPI Wallet", kind: .upi, sortOrder: 2),
        ]
        accounts.forEach(context.insert)

        for (i, item) in debitPack.enumerated() {
            let parent = Category(name: item.name, side: .debit, icon: item.icon, colorHex: item.color, sortOrder: i)
            context.insert(parent)
            for (j, sub) in item.subs.enumerated() {
                context.insert(Category(name: sub, side: .debit, icon: item.icon, colorHex: item.color,
                                        parentId: parent.id, sortOrder: j))
            }
        }
        for (i, item) in creditPack.enumerated() {
            context.insert(Category(name: item.name, side: .credit, icon: item.icon, colorHex: item.color, sortOrder: i))
        }
        try? context.save()
    }

    /// Icons used to be emoji; they are SF Symbol names now. Swaps any emoji that
    /// has a matching symbol (old seeds, old picker, restored old backups). Cheap,
    /// so it runs on every launch.
    static func migrateIcons(_ context: ModelContext) {
        guard let all = try? context.fetch(FetchDescriptor<Category>()) else { return }
        var changed = false
        for c in all where !CategoryIcon.isSymbol(c.icon) {
            if let symbol = CategoryIcon.symbol(forEmoji: c.icon) { c.icon = symbol; changed = true }
        }
        if changed { try? context.save() }
    }

    struct Pack { let icon: String; let name: String; let color: Int; let subs: [String] }

    static let debitPack: [Pack] = [
        Pack(icon: "fork.knife", name: "Food & Dining", color: 0xFF9F0A, subs: ["Restaurant", "Food Delivery", "Cafe & Snacks", "Chai/Tea"]),
        Pack(icon: "cart", name: "Groceries", color: 0x30D158, subs: ["Kirana", "Vegetables & Fruits", "Dairy", "Online Grocery"]),
        Pack(icon: "car", name: "Travel", color: 0x0A84FF, subs: ["Cab & Auto", "Metro & Bus", "Train", "Flight", "Hotel"]),
        Pack(icon: "motorcycle", name: "Vehicle", color: 0x5E5CE6, subs: ["Fuel", "Service & Repair", "Parking & Toll", "Insurance", "Wash"]),
        Pack(icon: "bag", name: "Shopping", color: 0xFF375F, subs: ["Clothes", "Electronics", "Online Shopping", "Footwear"]),
        Pack(icon: "cross.case", name: "Health", color: 0xFF453A, subs: ["Medicine", "Doctor", "Lab Tests", "Gym & Fitness"]),
        Pack(icon: "scissors", name: "Personal Care", color: 0xF2B880, subs: ["Salon", "Grooming", "Cosmetics"]),
        Pack(icon: "film", name: "Entertainment", color: 0xBF5AF2, subs: ["Movies", "Events", "Games", "Outings"]),
        Pack(icon: "play.rectangle", name: "Subscriptions", color: 0x64D2FF, subs: ["OTT", "Music", "Cloud & Apps"]),
        Pack(icon: "lightbulb", name: "Bills & Utilities", color: 0xFFD60A, subs: ["Electricity", "Mobile Recharge", "Internet", "Gas", "Water"]),
        Pack(icon: "house", name: "Home", color: 0xAC8E68, subs: ["Rent", "Maintenance", "Furniture", "House Help"]),
        Pack(icon: "graduationcap", name: "Education", color: 0x32ADE6, subs: ["Fees", "Books", "Courses"]),
        Pack(icon: "building.columns", name: "EMI & Loans", color: 0x8E8E93, subs: ["Home Loan", "Car Loan", "Credit Card Bill"]),
        Pack(icon: "chart.line.uptrend.xyaxis", name: "Investments", color: 0x34C759, subs: ["SIP", "Stocks", "FD/RD", "Gold"]),
        Pack(icon: "gift", name: "Gifts & Donations", color: 0xFF6482, subs: ["Gifts", "Donation", "Puja"]),
        Pack(icon: "briefcase", name: "Work", color: 0x0A84FF, subs: ["Office Supplies", "Client Meeting"]),
        Pack(icon: "doc.text", name: "Fees & Charges", color: 0x98989D, subs: ["Bank Charges", "Late Fee", "Tax"]),
        Pack(icon: "sparkles", name: "Other", color: 0xF2E8D5, subs: []),
    ]

    static let creditPack: [Pack] = [
        Pack(icon: "banknote", name: "Salary", color: 0x30D158, subs: []),
        Pack(icon: "laptopcomputer", name: "Freelance", color: 0x64D2FF, subs: []),
        Pack(icon: "building.2", name: "Business", color: 0x0A84FF, subs: []),
        Pack(icon: "key", name: "Rent Income", color: 0xAC8E68, subs: []),
        Pack(icon: "chart.line.uptrend.xyaxis", name: "Interest & Dividends", color: 0x34C759, subs: []),
        Pack(icon: "arrow.uturn.backward", name: "Refund & Cashback", color: 0xFF9F0A, subs: []),
        Pack(icon: "gift", name: "Gift", color: 0xFF6482, subs: []),
        Pack(icon: "indianrupeesign", name: "Cash In", color: 0xF2E8D5, subs: []),
        Pack(icon: "sparkles", name: "Other Income", color: 0x8E8E93, subs: []),
    ]

    static let peopleGroups: [(name: String, symbol: String, paysBack: Bool, isCompany: Bool)] = [
        ("Company", "briefcase.fill", true, true),
        ("Friends", "person.2.fill", true, false),
        ("Family", "house.fill", false, false),
    ]

    static let tagGroups: [(name: String, symbol: String)] = [
        ("Trips", "airplane"),
        ("Events", "party.popper.fill"),
        ("Projects", "folder.fill"),
    ]

    static let banks = ["HDFC", "SBI", "ICICI", "Axis", "Kotak", "Bank of Baroda", "PNB", "Yes Bank", "IDFC First", "IndusInd", "Canara", "Union Bank"]
}
