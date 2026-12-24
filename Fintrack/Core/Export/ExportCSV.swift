import Foundation

/// The entries as one plain table. Commas, quotes and line breaks follow RFC 4180.
nonisolated enum ExportCSV {
    nonisolated static func data(_ r: ExportReport) -> Data {
        var titles = ["Date", "Type", "Category", "Sub-category", "Note", "Account", "To account"]
        if r.options.people { titles.append("People") }
        titles += ["Tags", "Amount", "My spending", "My treats", "To get back"]
        if r.options.income { titles.append("Income") }
        titles.append("Received back")

        var lines = [titles.joined(separator: ",")]
        for e in r.rows {
            var cells = [day(e.date), e.type, text(e.category), text(e.sub), text(e.note), text(e.account), text(e.toAccount)]
            if r.options.people { cells.append(text(e.people)) }
            cells += [text(e.tags.joined(separator: ", ")), Money.plain(e.amount), part(e.mine), part(e.treat), part(e.back)]
            if r.options.income { cells.append(part(e.income)) }
            cells.append(part(e.received))
            lines.append(cells.joined(separator: ","))
        }
        // The mark at the start tells Excel that this is UTF-8; without it names in Hindi or Gujarati break.
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n").utf8)
    }

    /// 2026-11-03: every spreadsheet app reads this the same way.
    private nonisolated static func day(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private nonisolated static func part(_ p: Paise) -> String { p == 0 ? "" : Money.plain(p) }

    nonisolated static func text(_ s: String) -> String {
        var t = s
        // A spreadsheet runs text that starts like this as a formula. Notes can come from a bank message, so it must not.
        if let first = t.first, "=+-@\t\r".contains(first) { t = "'" + t }
        guard t.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return t }
        return "\"" + t.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

extension Money {
    /// 150050 → "1500.50": digits only, for files that other apps read.
    nonisolated static func plain(_ paise: Paise) -> String {
        let n = paise.magnitude
        return (paise < 0 ? "-" : "") + "\(n / 100)." + (n % 100 < 10 ? "0" : "") + "\(n % 100)"
    }
}
