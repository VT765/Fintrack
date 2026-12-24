// Export tests: builds a report from made-up entries, checks its numbers against `Ledger`, writes the
// Excel file (both designs) and the CSV, and reads them back with the app's own import reader.
// Run from the repo root; the files are left in the folder you name:
//   F=Fintrack; xcrun swiftc -swift-version 6 -default-isolation MainActor -o /tmp/exptest \
//     Tools/ExportTests/main.swift $F/Core/Export/*.swift $F/Core/Import/SheetReader.swift $F/Core/Money.swift \
//     $F/Core/Ledger.swift $F/DesignSystem/Palette.swift $F/Features/Export/ExportWorkbook.swift && /tmp/exptest /tmp/export
import Foundation

var fails = 0
func check(_ c: Bool, _ m: String) { if !c { fails += 1; print("FAIL:", m) } else { print("ok  ", m) } }
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let cal = Calendar.current
func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))! }
func rs(_ n: Double) -> Paise { Int((n * 100).rounded()) }

// MARK: Data
let cash = UUID(), hdfc = UUID(), upi = UUID(), none = UUID(), old = UUID()
let rahul = UUID(), priya = UUID(), mummy = UUID(), acme = UUID()
var categoryIds: [String: UUID] = [:]
var categories: [UUID: ExportSource.Category] = [:]
func category(_ name: String, in parent: String? = nil) {
    let id = UUID(); categoryIds[name] = id
    categories[id] = .init(name: name, parentId: parent.flatMap { categoryIds[$0] })
}
category("Home"); category("Rent", in: "Home"); category("Food & Dining"); category("Restaurant", in: "Food & Dining")
category("Travel"); category("Hotel", in: "Travel"); category("Health"); category("Work"); category("Salary")
let goa = UUID(), diwali = UUID()
let people: [UUID: ExportSource.Person] = [rahul: .init(name: "Rahul Mehta", group: "Friends"), priya: .init(name: "Priya Shah", group: "Friends"),
                                           mummy: .init(name: "Mummy", group: "Family"), acme: .init(name: "Acme Corp", group: "Company")]

var items: [ExportSource.Item] = []
func add(_ kind: EntryKind, _ rupees: Double, _ date: Date, _ account: UUID, to: UUID? = nil, _ cat: String? = nil, _ note: String = "",
         credit: CreditType? = nil, person: UUID? = nil, shares: [LedgerShare] = [], tags: [UUID] = [], deleted: Bool = false) {
    let whole = kind == .debit && shares.isEmpty ? [LedgerShare(personId: nil, amount: rs(rupees), mode: .mine)] : shares
    let e = LedgerEntry(id: UUID(), kind: kind, amount: rs(rupees), date: date, accountId: account, toAccountId: to, categoryId: cat.flatMap { categoryIds[$0] },
                        creditType: credit, personId: person, shares: whole, tagIds: tags, isDeleted: deleted)
    if let error = Validation.validate(e) { fails += 1; print("FAIL: made-up entry is not valid:", note, error) }
    items.append(.init(entry: e, note: note, createdAt: date))
}
func mine(_ n: Double) -> LedgerShare { .init(personId: nil, amount: rs(n), mode: .mine) }
func owes(_ p: UUID, _ n: Double) -> LedgerShare { .init(personId: p, amount: rs(n), mode: .paysBack) }

// Before the period.
add(.debit, 1200, day(2026, 10, 12), upi, "Restaurant", "Older dinner", shares: [owes(rahul, 1200)])
add(.credit, 90_000, day(2026, 10, 28), hdfc, "Salary", "Salary October", credit: .income)
// November 2026, added in a mixed order.
add(.debit, 2700.5, day(2026, 11, 21, 21), upi, "Restaurant", "Dinner, \"Baga\"\nbeach side", shares: [mine(900.5), owes(rahul, 900), owes(priya, 900)], tags: [goa])
add(.debit, 22_000, day(2026, 11, 1, 0), hdfc, "Rent", "November rent")
add(.debit, 7500, day(2026, 11, 21, 13), hdfc, "Hotel", "Goa stay", shares: [mine(2500), owes(rahul, 2500), owes(priya, 2500)], tags: [goa])
add(.debit, 1249, day(2026, 11, 5), hdfc, "Health", "=HYPERLINK(\"http://x\",\"Pharmacy\")", shares: [.init(personId: mummy, amount: rs(1249), mode: .treat)], tags: [diwali])
add(.debit, 4100, day(2026, 11, 11), hdfc, "Work", "Printer & <ink>", shares: [owes(acme, 4100)])
add(.credit, 3900, day(2026, 11, 19), hdfc, nil, "Claim paid", credit: .repayment, person: acme)
add(.writeOff, 200, day(2026, 11, 19, 13), Ledger.noAccount, nil, "", person: acme, shares: [mine(200)])
add(.credit, 1200, day(2026, 11, 10), upi, nil, "Paid back", credit: .repayment, person: rahul)
add(.transfer, 5000, day(2026, 11, 2), hdfc, to: cash, nil, "Cash for the month")
add(.credit, 92_500, day(2026, 11, 28), hdfc, "Salary", "Salary November", credit: .income)
add(.debit, 349, day(2026, 11, 29), none, nil, "नाश्ता 🍵")
add(.debit, 60, day(2026, 11, 30, 23), cash, "Restaurant", "")
add(.debit, 999, day(2026, 11, 15), cash, "Travel", "Deleted cab", deleted: true)
// After it.
add(.debit, 500, day(2026, 12, 1, 0), cash, "Travel", "December cab")

let accounts: [ExportSource.Account] = [
    .init(id: cash, name: "Cash", kind: "Cash", opening: rs(-300), isArchived: false, isReal: true),
    .init(id: hdfc, name: "HDFC Bank", kind: "Bank", opening: rs(1_84_300), isArchived: false, isReal: true),
    .init(id: upi, name: "UPI Wallet", kind: "UPI Wallet", opening: rs(26_450), isArchived: false, isReal: true),
    .init(id: old, name: "Closed bank", kind: "Bank", opening: 0, isArchived: true, isReal: true),
    .init(id: none, name: "No account", kind: "No account", opening: 0, isArchived: false, isReal: false)]
let source = ExportSource(items: items, accounts: accounts, categories: categories, people: people, tags: [goa: "Goa2026", diwali: "Diwali"])
let now = day(2026, 12, 24), custom = day(2026, 11, 20)...day(2026, 12, 2)
func report(_ p: ExportPeriod, _ o: ExportOptions = .init(), now: Date = now) -> ExportReport {
    ExportReport(source, span: p.span(now: now, first: items.map(\.entry.date).min(), custom: custom), options: o, now: now)
}

// MARK: Periods
func names(_ p: ExportPeriod, _ d: Date) -> String { let s = p.span(now: d, first: day(2025, 3, 5), custom: custom); return "\(s.title) | \(s.range)" }
check(names(.lastMonth, now) == "November 2026 | 1 – 30 November 2026", "last month: \(names(.lastMonth, now))")
check(names(.thisMonth, now) == "December 2026 | 1 – 24 December 2026", "this month stops today: \(names(.thisMonth, now))")
check(names(.lastMonth, day(2027, 1, 31)) == "December 2026 | 1 – 31 December 2026", "last month in January: \(names(.lastMonth, day(2027, 1, 31)))")
check(names(.financialYear, now) == "FY 2026–27 | 1 April – 24 December 2026", "financial year: \(names(.financialYear, now))")
check(names(.financialYear, day(2027, 3, 31)) == "FY 2026–27 | 1 April 2026 – 31 March 2027", "financial year in March: \(names(.financialYear, day(2027, 3, 31)))")
check(names(.all, now) == "All entries | 5 March 2025 – 24 December 2026", "all: \(names(.all, now))")
check(names(.custom, now) == "20 Nov – 2 Dec 2026 | 20 November – 2 December 2026", "custom: \(names(.custom, now))")

// MARK: Numbers
let r = report(.lastMonth)
check(r.rows.count == 12, "12 entries in November, none deleted, none from another month: \(r.rows.count)")
check(r.rows.map(\.date) == r.rows.map(\.date).sorted(), "oldest first")
check(r.fileName == "Fintrack November 2026" && report(.financialYear).fileName == "Fintrack FY 2026-27", "file names")
for e in r.rows where e.kind == .debit { check(e.amount == e.mine + e.treat + e.back, "debit adds up: \(e.note.prefix(12))") }
for e in r.rows where e.kind == .credit { check(e.amount == e.income + e.received, "credit adds up: \(e.note)") }
check(r.moneyOut == rs(22_000 + 7500 + 2700.5 + 1249 + 4100 + 349 + 60), "money out \(Money.format(r.moneyOut))")
check(r.mine == rs(22_000 + 2500 + 900.5 + 349 + 60 + 200), "my spending, with the closed ₹200: \(Money.format(r.mine))")
check(r.treat == rs(1249) && r.back == rs(10_900) && r.income == rs(92_500) && r.received == rs(5100), "treats, to get back, income, received back")
check(r.categories.reduce(0) { $0 + $1.amount } == r.mine, "categories add up to my spending")
check(r.categories.first == .init(name: "Home", amount: rs(22_000), count: 1), "sub-categories count under their category")
check(r.categories.map(\.name).contains("Uncategorised") && r.categories.map(\.name).contains("Written off"), "same names as Insights")
check(r.steps.map(\.name) == ["1 – 7 Nov", "8 – 14 Nov", "15 – 21 Nov", "22 – 30 Nov"] && r.steps.reduce(0) { $0 + $1.amount } == r.mine, "weeks add up \(r.steps.map(\.name))")
check(r.tags == [.init(name: "#Goa2026", mine: rs(3400.5), all: rs(10_200.5), count: 2), .init(name: "#Diwali", mine: 0, all: rs(1249), count: 1)], "tags")
for d in r.dues { check(d.before + d.paid - d.returned - d.closed == d.now, "dues add up: \(d.name)") }
check(r.dues.map(\.name) == ["Priya Shah", "Rahul Mehta", "Acme Corp"], "who owes most comes first, treats are no dues: \(r.dues.map(\.name))")
check(r.dues[1] == .init(name: "Rahul Mehta", group: "Friends", before: rs(1200), paid: rs(3400), returned: rs(1200), closed: 0, now: rs(3400)), "Rahul")
check(r.dues[2].closed == rs(200) && r.dues[2].now == 0, "Acme is settled")
for a in r.accounts { check(a.opening + a.cameIn - a.wentOut + a.movedIn - a.movedOut == a.closing, "account adds up: \(a.name)") }
check(r.accounts.map(\.name) == ["Cash", "HDFC Bank", "UPI Wallet"], "no archived empty account, no \"No account\"")
check(r.accounts[0].opening == rs(-300) && r.accounts[1].opening == rs(2_74_300), "opening balances count what came before")
check(r.accountsNote == "Entries without an account aren't counted here: ₹349 out.", "note about the loose entry: \(r.accountsNote ?? "nil")")
let all = report(.all), balances = accounts.filter(\.isReal).reduce(0) { $0 + Ledger.balance(account: $1.id, opening: $1.opening, entries: items.map(\.entry)) }
check(all.accounts.reduce(0) { $0 + $1.closing } == balances, "everything: closing is the total balance in Profile")
check(all.stepsTitle == "Month by month" && all.steps.map(\.name) == ["October 2026", "November 2026", "December 2026"] && all.steps.reduce(0) { $0 + $1.amount } == all.mine, "months \(all.steps.map(\.name))")
let short = report(.custom)
check(short.steps.reduce(0) { $0 + $1.amount } == short.mine && short.rows.count == 6, "custom range: \(short.rows.count) entries, \(short.steps.map(\.name))")
let nothing = report(.lastMonth, now: day(2024, 6, 10))
check(nothing.rows.isEmpty && nothing.moneyOut == 0, "an empty month")

// MARK: Excel
let art = ExportWorkbook.Art(logo: Data([0x89, 0x50, 0x4E, 0x47]), logoSize: CGSize(width: 120, height: 36), rosette: Data([0x89, 0x50, 0x4E, 0x47]))
func write(_ r: ExportReport, _ art: ExportWorkbook.Art?, _ name: String) throws -> [Sheet] {
    let data = ExportWorkbook(report: r, art: art).data()
    try data.write(to: out.appendingPathComponent(name + ".xlsx"))
    return try SheetReader.read(data, fileName: name + ".xlsx")
}
func number(_ c: SheetCell) -> Paise { if case .number(let n) = c { rs(n) } else { 0 } }
let nice = try write(r, art, "design"), plain = try write(r, nil, "plain")
check(nice.map(\.name) == ["summary", "entries", "paid for", "dues", "accounts"] && plain.map(\.name) == ["Summary", "Entries", "Paid for", "Dues", "Accounts"], "five sheets")
for (sheets, header, name) in [(nice, 2, "design"), (plain, 0, "plain")] {
    let s = sheets[1], titles = s.rows[header].map(\.text)
    check(titles == ["Date", "Type", "Category", "Sub-category", "Note", "Account", "To account", "People", "Tags", "Amount", "My spending", "My treats", "To get back", "Income", "Received back"], "\(name): 15 columns")
    let rows = Array(s.rows[(header + 1)...].prefix(r.rows.count))
    check(zip(rows, r.rows).allSatisfy { row, e in number(row[9]) == e.amount && row[1].text == e.type && row[4].text == e.note }, "\(name): every entry, amount and note comes back as it was")
    if case .date(let d) = rows[0][0] { check(cal.isDate(d, inSameDayAs: r.rows[0].date), "\(name): dates are real dates") } else { check(false, "\(name): dates are real dates") }
    let totals = s.rows[name == "design" ? 1 : header + 1 + r.rows.count]
    check(totals[10...14].map(number) == [r.mine, r.treat, r.back, r.income, r.received], "\(name): totals \(totals[10...14].map(\.text))")
    check(sheets[3].rows.contains { $0.first?.text == "Acme Corp" } && sheets[4].rows.contains { $0.first?.text == r.accountsNote }, "\(name): dues, and the note under the accounts")
}

// MARK: CSV
let csv = ExportCSV.data(r)
try csv.write(to: out.appendingPathComponent("entries.csv"))
let table = CSV.parse(String(decoding: csv, as: UTF8.self))
check(csv.starts(with: [0xEF, 0xBB, 0xBF]) && table.count == r.rows.count + 1 && table.allSatisfy { $0.count == 15 }, "CSV: \(table.count - 1) rows of 15")
check(table[1][0] == "2026-11-01" && table[1][9] == "22000.00", "CSV: dates and amounts")
check(table.contains { $0[4] == "Dinner, \"Baga\"\nbeach side" && $0[9] == "2700.50" }, "CSV: comma, quotes and line break in a note")
check(table.contains { $0[4].hasPrefix("'=HYPERLINK") }, "CSV: a note can't run as a formula")

// MARK: What is left out
func words(_ sheets: [Sheet]) -> String { sheets.flatMap { $0.rows.flatMap { $0.map(\.text) } }.joined(separator: "|") }
let closed = report(.lastMonth, .init(income: false)), closedText = try words(write(closed, art, "no income")) + String(decoding: ExportCSV.data(closed), as: UTF8.self)
check(!closedText.contains("Salary") && !closedText.contains("92500") && !closedText.contains("Income") && !closedText.contains("Closing"), "without income: no salary, no balances anywhere")
check(closed.rows.count == 11 && closed.mine == r.mine && closed.received == r.received, "without income: the rest stays")
let alone = report(.lastMonth, .init(people: false)), aloneText = try words(write(alone, nil, "no people")) + String(decoding: ExportCSV.data(alone), as: UTF8.self)
check(!people.values.contains { aloneText.contains($0.name) } && alone.mine == r.mine, "without people: no names anywhere")
check(try write(report(.lastMonth, .init(summary: false, people: false, income: false)), art, "entries only").map(\.name) == ["entries"], "only the entries")
check(ExportWorkbook.sheetNames(.init()) == plain.map(\.name), "the preview counts the sheets right")

// Many entries.
var many = source
many.items = (0..<5000).map { i in
    .init(entry: LedgerEntry(id: UUID(), kind: .debit, amount: 1000 + i, date: day(2026, 4 + i % 8, 1 + i % 28), accountId: cash, toAccountId: nil, categoryId: categoryIds["Travel"], creditType: nil, personId: nil,
                             shares: [LedgerShare(personId: nil, amount: 1000 + i, mode: .mine)]), note: "Entry \(i)", createdAt: now)
}
let clock = ContinuousClock(), begin = clock.now
let big = ExportReport(many, span: ExportPeriod.all.span(now: now, first: day(2026, 4, 1), custom: custom), options: .init(), now: now)
let bigFile = ExportWorkbook(report: big, art: nil).data()
check(big.rows.count == 5000 && !bigFile.isEmpty, "5,000 entries: \(bigFile.count / 1024) KB in \(clock.now - begin)")

print(fails == 0 ? "ALL PASS" : "\(fails) FAILED")
exit(fails == 0 ? 0 : 1)
