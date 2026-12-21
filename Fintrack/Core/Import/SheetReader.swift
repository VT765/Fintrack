import Foundation
import Compression

/// One cell from a spreadsheet, typed as well as the file allows.
nonisolated enum SheetCell: Equatable, Sendable {
    case empty
    case text(String)
    case number(Double)
    case date(Date)

    /// The cell as plain text, for showing and keyword matching.
    nonisolated var text: String {
        switch self {
        case .empty: ""
        case .text(let s): s
        case .number(let n): n == n.rounded() && abs(n) < 1e15 ? String(Int64(n)) : String(n)
        // Local day, day first (21/12/2025): what the sheet shows, not UTC.
        case .date(let d): d.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Locale(identifier: "en_IN")))
        }
    }

    nonisolated var isEmpty: Bool {
        if case .text(let s) = self { return s.trimmingCharacters(in: .whitespaces).isEmpty }
        return self == .empty
    }
}

/// A sheet as rows of cells (ragged rows allowed).
nonisolated struct Sheet: Sendable {
    var name: String
    var rows: [[SheetCell]]
}

nonisolated enum SheetReadError: Error, Equatable {
    case notASpreadsheet
    case damaged
    case empty
}

/// Reads .xlsx (Office Open XML) and .csv / .tsv files with no third-party code.
nonisolated enum SheetReader {
    nonisolated static func read(_ data: Data, fileName: String) throws -> [Sheet] {
        let ext = (fileName as NSString).pathExtension.lowercased()
        let isZip = data.starts(with: [0x50, 0x4B, 0x03, 0x04])
        if ext == "xlsx" || isZip {
            return try XLSX.read(data)
        }
        if ext == "xls" || ext == "numbers" { throw SheetReadError.notASpreadsheet }
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) else {
            throw SheetReadError.notASpreadsheet
        }
        let rows = CSV.parse(text)
        guard !rows.isEmpty else { throw SheetReadError.empty }
        return [Sheet(name: (fileName as NSString).deletingPathExtension, rows: rows.map { $0.map(CSV.cell) })]
    }
}

// MARK: - CSV

nonisolated enum CSV {
    /// RFC 4180 parsing: quoted fields, doubled quotes, CR/LF/CRLF line ends.
    /// The delimiter (comma, semicolon, tab or pipe) is detected from the first line.
    nonisolated static func parse(_ raw: String) -> [[String]] {
        var text = raw
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let delimiter = detectDelimiter(text)
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var chars = text.makeIterator()
        var pending: Character? = nil

        func endField() { row.append(field); field = "" }
        func endRow() {
            endField()
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }

        while let c = pending ?? chars.next() {
            pending = nil
            if inQuotes {
                if c == "\"" {
                    let next = chars.next()
                    if next == "\"" { field.append("\"") } else { inQuotes = false; pending = next }
                } else {
                    field.append(c)
                }
            } else if c == "\"" && field.isEmpty {
                inQuotes = true
            } else if c == delimiter {
                endField()
            } else if c == "\n" || c == "\r" || c == "\r\n" {
                endRow()
            } else {
                field.append(c)
            }
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows
    }

    nonisolated static func detectDelimiter(_ text: String) -> Character {
        let firstLine = text.prefix { $0 != "\n" && $0 != "\r" && $0 != "\r\n" }
        var counts: [Character: Int] = [",": 0, ";": 0, "\t": 0, "|": 0]
        var inQuotes = false
        for c in firstLine {
            if c == "\"" { inQuotes.toggle() }
            if !inQuotes, counts[c] != nil { counts[c]! += 1 }
        }
        let best = counts.max { a, b in a.value != b.value ? a.value < b.value : a.key != "," }
        return (best?.value ?? 0) > 0 ? best!.key : ","
    }

    /// Plain numbers become numbers; everything else stays text (dates are parsed later).
    nonisolated static func cell(_ s: String) -> SheetCell {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return .empty }
        if let n = Double(t), t.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" }) { return .number(n) }
        return .text(t)
    }
}

// MARK: - XLSX

nonisolated enum XLSX {
    nonisolated static func read(_ data: Data) throws -> [Sheet] {
        let zip = try Zip(data)
        guard let workbook = zip.file("xl/workbook.xml") else { throw SheetReadError.notASpreadsheet }
        let rels = zip.file("xl/_rels/workbook.xml.rels").map(Rels.parse) ?? [:]
        let shared = zip.file("xl/sharedStrings.xml").map(SharedStrings.parse) ?? []
        let dateStyles = zip.file("xl/styles.xml").map(Styles.dateStyleIndexes) ?? []

        var sheets: [Sheet] = []
        for entry in WorkbookSheets.parse(workbook) {
            var target = rels[entry.relId] ?? "worksheets/sheet\(sheets.count + 1).xml"
            if target.hasPrefix("/") { target.removeFirst() } else { target = "xl/" + target }
            guard let xml = zip.file(target) else { continue }
            let rows = SheetXML.parse(xml, shared: shared, dateStyles: dateStyles)
            sheets.append(Sheet(name: entry.name, rows: rows))
        }
        guard !sheets.isEmpty else { throw SheetReadError.empty }
        return sheets
    }

    /// Excel day serial (1900 date system) → Date, at local midnight plus any time part.
    nonisolated static func date(fromSerial serial: Double) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let base = cal.date(from: DateComponents(year: 1899, month: 12, day: 30))!
        let days = serial.rounded(.down)
        let seconds = ((serial - days) * 86_400).rounded()
        let day = cal.date(byAdding: .day, value: Int(days), to: base)!
        return day.addingTimeInterval(seconds)
    }

    /// "AB12" → 27 (zero-based column index).
    nonisolated static func columnIndex(_ ref: String) -> Int {
        var n = 0
        for ch in ref.uppercased() {
            guard let a = ch.asciiValue, a >= 65, a <= 90 else { break }
            n = n * 26 + Int(a - 64)
        }
        return max(n - 1, 0)
    }
}

// MARK: Zip (stored + deflate)

private nonisolated struct Zip {
    private let data: Data
    private var entries: [String: (method: UInt16, compressed: Int, size: Int, offset: Int)] = [:]

    nonisolated init(_ data: Data) throws {
        self.data = data
        let bytes = [UInt8](data)
        guard bytes.count > 22 else { throw SheetReadError.damaged }
        // End of central directory: search back from the end (comment can be up to 64 KB).
        var eocd = -1
        var i = bytes.count - 22
        let stop = max(0, bytes.count - 22 - 65_535)
        while i >= stop {
            if bytes[i] == 0x50, bytes[i + 1] == 0x4B, bytes[i + 2] == 0x05, bytes[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw SheetReadError.damaged }
        let count = Int(Zip.u16(bytes, eocd + 10))
        var p = Int(Zip.u32(bytes, eocd + 16))
        for _ in 0..<count {
            guard p + 46 <= bytes.count, Zip.u32(bytes, p) == 0x02014B50 else { throw SheetReadError.damaged }
            let method = Zip.u16(bytes, p + 10)
            let compressed = Int(Zip.u32(bytes, p + 20))
            let size = Int(Zip.u32(bytes, p + 24))
            let nameLen = Int(Zip.u16(bytes, p + 28))
            let extraLen = Int(Zip.u16(bytes, p + 30))
            let commentLen = Int(Zip.u16(bytes, p + 32))
            let offset = Int(Zip.u32(bytes, p + 42))
            guard p + 46 + nameLen <= bytes.count else { throw SheetReadError.damaged }
            let name = String(decoding: bytes[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            entries[name] = (method, compressed, size, offset)
            p += 46 + nameLen + extraLen + commentLen
        }
    }

    nonisolated func file(_ name: String) -> Data? {
        guard let e = entries[name] else { return nil }
        let bytes = data
        let base = bytes.startIndex
        let h = e.offset
        guard h + 30 <= bytes.count else { return nil }
        let header = [UInt8](bytes[(base + h)..<(base + h + 30)])
        guard Zip.u32(header, 0) == 0x04034B50 else { return nil }
        let start = h + 30 + Int(Zip.u16(header, 26)) + Int(Zip.u16(header, 28))
        guard start + e.compressed <= bytes.count else { return nil }
        let raw = bytes[(base + start)..<(base + start + e.compressed)]
        switch e.method {
        case 0: return Data(raw)
        case 8: return Zip.inflate(Data(raw), size: e.size)
        default: return nil
        }
    }

    /// Raw deflate → bytes. Apple's COMPRESSION_ZLIB is raw deflate (no zlib header).
    nonisolated private static func inflate(_ input: Data, size: Int) -> Data? {
        guard size > 0 else { return Data() }
        var out = Data(count: size)
        let written = out.withUnsafeMutableBytes { dst in
            input.withUnsafeBytes { src in
                compression_decode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, size,
                                          src.bindMemory(to: UInt8.self).baseAddress!, input.count,
                                          nil, COMPRESSION_ZLIB)
            }
        }
        guard written == size else { return nil }
        return out
    }

    nonisolated private static func u16(_ b: [UInt8], _ i: Int) -> UInt16 {
        UInt16(b[i]) | UInt16(b[i + 1]) << 8
    }

    nonisolated private static func u32(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
    }
}

// MARK: XML pieces

/// Collects elements with a tiny XMLParser delegate. Names are compared without prefixes.
private nonisolated final class XMLWalker: NSObject, XMLParserDelegate {
    var onStart: (String, [String: String]) -> Void = { _, _ in }
    var onEnd: (String) -> Void = { _ in }
    var onText: (String) -> Void = { _ in }

    func run(_ data: Data) {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldProcessNamespaces = false
        parser.parse()
    }

    private func local(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        onStart(local(elementName), attributeDict)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        onEnd(local(elementName))
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        onText(string)
    }
}

private nonisolated enum WorkbookSheets {
    nonisolated static func parse(_ data: Data) -> [(name: String, relId: String)] {
        var out: [(String, String)] = []
        let w = XMLWalker()
        w.onStart = { name, attrs in
            guard name == "sheet" else { return }
            let rel = attrs["r:id"] ?? attrs.first { $0.key.hasSuffix(":id") }?.value ?? ""
            out.append((attrs["name"] ?? "Sheet", rel))
        }
        w.run(data)
        return out
    }
}

private nonisolated enum Rels {
    nonisolated static func parse(_ data: Data) -> [String: String] {
        var out: [String: String] = [:]
        let w = XMLWalker()
        w.onStart = { name, attrs in
            if name == "Relationship", let id = attrs["Id"], let target = attrs["Target"] { out[id] = target }
        }
        w.run(data)
        return out
    }
}

private nonisolated enum SharedStrings {
    /// Each <si> becomes one string: its <t> runs joined (rich text keeps only the text).
    nonisolated static func parse(_ data: Data) -> [String] {
        var out: [String] = []
        var current = ""
        var inT = false
        var inPhonetic = false
        let w = XMLWalker()
        w.onStart = { name, _ in
            switch name {
            case "si": current = ""
            case "t": inT = true
            case "rPh": inPhonetic = true
            default: break
            }
        }
        w.onEnd = { name in
            switch name {
            case "si": out.append(current)
            case "t": inT = false
            case "rPh": inPhonetic = false
            default: break
            }
        }
        w.onText = { s in if inT && !inPhonetic { current += s } }
        w.run(data)
        return out
    }
}

private nonisolated enum Styles {
    /// Indexes into cellXfs whose number format shows a date.
    nonisolated static func dateStyleIndexes(_ data: Data) -> Set<Int> {
        var custom: [Int: String] = [:]
        var xfFormats: [Int] = []
        var inCellXfs = false
        let w = XMLWalker()
        w.onStart = { name, attrs in
            switch name {
            case "numFmt":
                if let id = attrs["numFmtId"].flatMap(Int.init), let code = attrs["formatCode"] { custom[id] = code }
            case "cellXfs":
                inCellXfs = true
            case "xf" where inCellXfs:
                xfFormats.append(attrs["numFmtId"].flatMap(Int.init) ?? 0)
            default:
                break
            }
        }
        w.onEnd = { name in if name == "cellXfs" { inCellXfs = false } }
        w.run(data)

        var out = Set<Int>()
        for (i, fmt) in xfFormats.enumerated() where isDateFormat(fmt, custom[fmt]) { out.insert(i) }
        return out
    }

    nonisolated static func isDateFormat(_ id: Int, _ code: String?) -> Bool {
        if (14...22).contains(id) || (45...47).contains(id) || (27...36).contains(id) || (50...58).contains(id) { return true }
        guard let code else { return false }
        // Drop quoted text and [colour]/[locale] parts, then look for date letters.
        var cleaned = ""
        var inQuote = false
        var inBracket = false
        for c in code {
            if c == "\"" { inQuote.toggle(); continue }
            if c == "[" { inBracket = true; continue }
            if c == "]" { inBracket = false; continue }
            if !inQuote && !inBracket { cleaned.append(c) }
        }
        let lower = cleaned.lowercased()
        return lower.contains("d") || lower.contains("y") || (lower.contains("m") && !lower.contains("0"))
    }
}

private nonisolated enum SheetXML {
    nonisolated static func parse(_ data: Data, shared: [String], dateStyles: Set<Int>) -> [[SheetCell]] {
        var rows: [Int: [Int: SheetCell]] = [:]
        var rowIndex = -1
        var col = 0
        var type = ""
        var style = 0
        var value = ""
        var inValue = false
        var inInline = false
        var nextCol = 0

        let w = XMLWalker()
        w.onStart = { name, attrs in
            switch name {
            case "row":
                rowIndex = (attrs["r"].flatMap(Int.init) ?? (rowIndex + 2)) - 1
                nextCol = 0
            case "c":
                col = attrs["r"].map(XLSX.columnIndex) ?? nextCol
                nextCol = col + 1
                type = attrs["t"] ?? "n"
                style = attrs["s"].flatMap(Int.init) ?? 0
                value = ""
            case "v":
                inValue = true
            case "is":
                inInline = true
            case "t" where inInline:
                inValue = true
            default:
                break
            }
        }
        w.onText = { s in if inValue { value += s } }
        w.onEnd = { name in
            switch name {
            case "v", "t":
                inValue = false
            case "is":
                inInline = false
            case "c":
                let cell: SheetCell
                switch type {
                case "s":
                    let i = Int(value) ?? -1
                    cell = shared.indices.contains(i) ? .text(shared[i]) : .empty
                case "inlineStr", "str":
                    cell = value.isEmpty ? .empty : .text(value)
                case "b":
                    cell = .text(value == "1" ? "TRUE" : "FALSE")
                case "e":
                    cell = .empty
                default:
                    if let n = Double(value) {
                        cell = dateStyles.contains(style) ? .date(XLSX.date(fromSerial: n)) : .number(n)
                    } else {
                        cell = value.isEmpty ? .empty : .text(value)
                    }
                }
                if rowIndex >= 0, cell != .empty { rows[rowIndex, default: [:]][col] = cell }
            default:
                break
            }
        }
        w.run(data)

        guard let last = rows.keys.max() else { return [] }
        return (0...last).map { r in
            guard let cells = rows[r], let width = cells.keys.max() else { return [] }
            return (0...width).map { cells[$0] ?? .empty }
        }
    }
}
