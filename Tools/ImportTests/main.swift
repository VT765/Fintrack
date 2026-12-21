// Spreadsheet import tests: real .xlsx files (made with openpyxl) and tricky CSVs.
// Run from the repo root:
//   F=Fintrack; xcrun swiftc -swift-version 6 -default-isolation MainActor -o /tmp/imptest \
//     Tools/ImportTests/main.swift $F/Core/Import/*.swift $F/Core/Money.swift $F/Core/Ledger.swift \
//     $F/Data/Models.swift $F/Data/SchemaV1.swift && /tmp/imptest Tools/ImportTests/files
import Foundation
var fails = 0
func check(_ c: Bool, _ m: String) { if !c { fails += 1; print("FAIL:", m) } else { print("ok  ", m) } }
let dir = CommandLine.arguments[1]
func load(_ n: String) throws -> [Sheet] { try SheetReader.read(Data(contentsOf: URL(fileURLWithPath: dir + "/" + n)), fileName: n) }
let cal = Calendar.current
func ymd(_ d: Date) -> String { let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: d); return "\(c.year!)-\(c.month!)-\(c.day!) \(c.hour!):\(c.minute!)" }

// categories like the seed
var cats: [ImportName] = []
for n in ["Food & Dining", "Groceries", "Travel", "Vehicle", "Shopping", "Entertainment", "Bills & Utilities", "Home", "Other"] { cats.append(ImportName(id: UUID(), name: n)) }
for n in ["Salary", "Freelance", "Interest & Dividends", "Refund & Cashback", "Other Income"] { cats.append(ImportName(id: UUID(), name: n, side: .credit)) }
func cat(_ n: String) -> UUID? { cats.first { $0.name == n }?.id }
let cash = UUID(), hdfc = UUID(), upi = UUID()
let accts = [ImportName(id: cash, name: "Cash"), ImportName(id: hdfc, name: "HDFC Bank"), ImportName(id: upi, name: "UPI Wallet")]

func run(_ sheet: Sheet, existing: [ImportExisting] = [], positiveIsIncome: Bool = false) -> ([ImportDraft], [ImportSkip], [ImportColumn], Int) {
  let h = ImportMapper.headerRow(in: sheet.rows)
  let cols = ImportMapper.guessColumns(sheet.rows[h])
  let o = ImportOptions(headerRow: h, columns: cols, positiveIsIncome: positiveIsIncome, defaultAccountId: cash,
                        defaultDebitCategoryId: cat("Other"), defaultCreditCategoryId: cat("Other Income"))
  let r = ImportMapper.drafts(rows: sheet.rows, options: o, categories: cats, accounts: accts, existing: existing)
  return (r.drafts, r.skipped, cols, h)
}

// 1. bank statement xlsx
let st = try load("statement.xlsx")
check(st.map(\.name) == ["Statement", "Notes"], "sheet names \(st.map(\.name))")
var (d, sk, cols, h) = run(st[0])
check(h == 3, "header row found \(h)")
check(cols == [.date, .description, .ignore, .ignore, .debit, .credit, .ignore], "columns \(cols)")
check(d.count == 4, "4 drafts \(d.count)")
check(d.map(\.kind) == [.debit, .credit, .debit, .debit], "kinds")
check(d.map(\.amount) == [45000, 5000000, 23050, 129900], "amounts \(d.map(\.amount))")
check(ymd(d[0].date) == "2025-12-1 0:0", "excel date \(ymd(d[0].date))")
check(d[0].categoryId == cat("Food & Dining") && d[1].categoryId == cat("Salary") && d[2].categoryId == cat("Travel") && d[3].categoryId == cat("Shopping"), "keyword categories")
check(sk.count == 1 && sk[0].reason == "Date not readable", "total row skipped \(sk.map(\.reason))")
// duplicates against existing
let ex = [ImportExisting(kind: .debit, amount: 45000, date: d[0].date.addingTimeInterval(3600 * 13), note: "")]
let dup = run(st[0], existing: ex).0
check(dup[0].isDuplicate && !dup[0].include && !dup[2].isDuplicate, "duplicate flagged")

// 2. personal tracker xlsx with text dates and ₹ text
(d, sk, cols, h) = run(try load("tracker.xlsx")[0])
check(cols == [.date, .description, .category, .amount, .type, .account], "tracker columns \(cols)")
check(d.count == 4, "tracker drafts \(d.count) skipped \(sk.map { "\($0.row):\($0.reason)" })")
check(d[0].amount == 120050 && d[0].kind == .debit && d[0].categoryId == cat("Groceries") && d[0].accountId == hdfc, "row 1 ₹1,200.50 Groceries HDFC")
check(d[1].amount == 1500000 && d[1].kind == .credit && d[1].categoryId == cat("Freelance") && d[1].accountId == upi, "row 2 Cr freelance UPI \(d[1])")
check(ymd(d[1].date) == "2025-12-22 0:0", "dd-MMM-yyyy date")
check(d[2].amount == 60000 && d[2].kind == .debit && d[2].categoryId == cat("Entertainment") && d[2].accountId == cash, "(600) entertainment cash")
check(d[3].amount == 85000 && ymd(d[3].date) == "2025-12-25 19:30" && d[3].categoryId == cat("Food & Dining"), "datetime cell + partial category \(ymd(d[3].date))")
check(sk.map(\.reason) == ["Date not readable", "No amount"], "tracker skips \(sk.map(\.reason))")

// 3. semicolon CSV with quotes, newline in field, decimal comma, BOM
let semi = try load("semi.csv")[0]
check(semi.rows.count == 5, "semi rows \(semi.rows.count)")
check(semi.rows[1][1] == .text("Rent; November") && semi.rows[2][1] == .text("Coffee, \"large\"") && semi.rows[3][1] == .text("Refund\nAmazon"), "csv quoting")
(d, sk, cols, h) = run(semi)
check(cols == [.date, .description, .amount], "semi cols \(cols)")
check(d.map(\.amount) == [2500000, 18000, 150000, 32000], "semi amounts \(d.map(\.amount))")
check(d.map(\.kind) == [.debit, .debit, .credit, .debit], "semi kinds")
check(ymd(d[0].date) == "2025-11-1 0:0", "dd/MM first")
check(d[2].categoryId == cat("Refund & Cashback") && d[3].categoryId == cat("Food & Dining") && d[0].categoryId == cat("Home"), "semi categories")

// 4. bank CSV with Debit/Credit columns, ISO and Indian dates mixed, CRLF
(d, sk, cols, h) = run(try load("bank.csv")[0])
check(cols == [.date, .description, .debit, .credit], "bank cols \(cols)")
check(d.map(\.amount) == [185000, 4217, 90000] && d.map(\.kind) == [.debit, .credit, .debit], "bank amounts/kinds \(d.map(\.amount))")
check(ymd(d[2].date) == "2025-11-10 0:0", "10/11 is 10 Nov")
check(d[0].categoryId == cat("Bills & Utilities") && d[1].categoryId == cat("Interest & Dividends") && d[2].categoryId == cat("Vehicle"), "bank categories")

// 5. amount parsing edge cases
func amt(_ s: String) -> String { ImportMapper.amount(.text(s)).map { "\($0.paise)\($0.kind.map { " \($0)" } ?? "")" } ?? "nil" }
check(amt("₹ 1,23,456.78") == "12345678", "lakh grouping \(amt("₹ 1,23,456.78"))")
check(amt("Rs. 500") == "50000", "Rs.")
check(amt("INR 2,500.00 Dr") == "250000 debit", "Dr suffix \(amt("INR 2,500.00 Dr"))")
check(amt("1,234,50") == "123450", "1,234,50 → decimal comma \(amt("1,234,50"))")
check(amt("1.234,50") == "123450", "european")
check(amt("−75") == "7500 debit", "unicode minus")
check(amt("abc") == "nil" && amt("0") == "nil", "junk")
check(ImportMapper.amount(.number(-42.5))!.paise == 4250 && ImportMapper.amount(.number(-42.5))!.kind == .debit, "negative number")
// header guessing
check(ImportMapper.guess("Particulars") == .description, "particulars")
check(ImportMapper.guess("Transaction Remarks") == .description, "remarks")
check(ImportMapper.guess("Dr/Cr") == .type && ImportMapper.guess("Debit/Credit") == .type, "type cols")
check(ImportMapper.guess("Amount (INR)") == .amount && ImportMapper.guess("Value Date") == .ignore, "amount/value date")
// damaged / wrong files
check((try? SheetReader.read(Data([0x50, 0x4B, 0x03, 0x04, 1, 2, 3]), fileName: "x.xlsx")) == nil, "damaged xlsx throws")
check((try? SheetReader.read(Data(), fileName: "x.xls")) == nil, "xls refused")
// positive-is-income switch
let pos = Sheet(name: "p", rows: [[.text("Date"), .text("Amount")], [.text("01/12/2025"), .number(100)]])
check(run(pos).0[0].kind == .debit && run(pos, positiveIsIncome: true).0[0].kind == .credit, "positive switch")
print(fails == 0 ? "ALL PASS" : "\(fails) FAILED")
