import Foundation
import Compression

// Writes .xlsx files (Office Open XML) with no third-party code: the other half of `SheetReader`.

nonisolated enum CellValue: Sendable, Equatable {
    case blank
    case text(String)
    case number(Int)
    /// 0…1, shown as a percentage by the style's format.
    case fraction(Double)
    case money(Paise)
    case date(Date)
    /// A formula with the value it has now. Previews on a phone don't calculate, they show this value.
    case formula(String, Formula)

    enum Formula: Sendable, Equatable { case money(Paise), fraction(Double), text(String) }
}

/// How a cell looks. Equal styles are stored once in the file.
nonisolated struct CellStyle: Hashable, Sendable {
    enum Align: String, Sendable { case left, right }
    enum Weight: String, Sendable { case thin, medium }
    struct Edge: Hashable, Sendable { var weight: Weight = .thin, color: Int = 0 }

    var font = "Arial"
    var size = 10.0
    var bold = false
    var color: Int?
    var fill: Int?
    var top: Edge?
    var bottom: Edge?
    var format: String?
    var align: Align?
    var indent = 0

    nonisolated func with(_ change: (inout CellStyle) -> Void) -> CellStyle { var s = self; change(&s); return s }
}

nonisolated struct SheetImage: Sendable {
    var png: Data
    var name: String
    /// The cell its corner is in, and how far inside it. Sizes in pixels.
    var row: Int, column: Int, x = 0, y = 0, width: Int, height: Int
}

nonisolated struct WorkbookSheet: Sendable {
    var name: String
    var widths: [Double]
    var showsGrid = true
    var tab: Int?
    /// Rows and columns that stay in view.
    var frozenRows = 0, frozenColumns = 0
    /// The header row and the last row of a table that can be filtered.
    var filter: (first: Int, last: Int, columns: Int)?
    var landscape = false
    var images: [SheetImage] = []
    fileprivate(set) var cells: [[(value: CellValue, style: CellStyle)?]] = []
    fileprivate var heights: [Int: Double] = [:]

    nonisolated init(name: String, widths: [Double]) { self.name = name; self.widths = widths }

    nonisolated mutating func set(_ row: Int, _ column: Int, _ value: CellValue, _ style: CellStyle) {
        while cells.count <= row { cells.append([]) }
        while cells[row].count <= column { cells[row].append(nil) }
        cells[row][column] = (value, style)
    }

    nonisolated mutating func height(_ row: Int, _ points: Double) {
        while cells.count <= row { cells.append([]) }
        heights[row] = points
    }

    fileprivate struct Corner { var column: Int, x: Int, row: Int, y: Int }

    /// The size of a column and a row in pixels: 7 for each character and 5 around them; 4 for every 3 points.
    private nonisolated func columnPixels(_ c: Int) -> Int { c < widths.count ? Int(widths[c] * 7) + 5 : 64 }
    private nonisolated func rowPixels(_ r: Int) -> Int { Int(((heights[r] ?? Self.rowHeight) * 4 / 3).rounded()) }
    fileprivate static let rowHeight = 15.0

    /// Where a picture begins and ends, in cells, and how far it is from the corner of the sheet.
    fileprivate nonisolated func place(_ i: SheetImage) -> (from: Corner, to: Corner, left: Int, top: Int) {
        var end = Corner(column: i.column, x: i.x + i.width, row: i.row, y: i.y + i.height)
        while end.x >= columnPixels(end.column) { end.x -= columnPixels(end.column); end.column += 1 }
        while end.y >= rowPixels(end.row) { end.y -= rowPixels(end.row); end.row += 1 }
        return (Corner(column: i.column, x: i.x, row: i.row, y: i.y), end,
                (0..<i.column).reduce(i.x) { $0 + columnPixels($1) }, (0..<i.row).reduce(i.y) { $0 + rowPixels($1) })
    }

    /// (3, 1) → "B4"
    nonisolated static func ref(_ row: Int, _ column: Int, fixed: Bool = false) -> String {
        let d = fixed ? "$" : ""
        return d + letters(column) + d + "\(row + 1)"
    }

    nonisolated static func letters(_ column: Int) -> String {
        var n = column, out = ""
        repeat { out = String(UnicodeScalar(UInt8(65 + n % 26))) + out; n = n / 26 - 1 } while n >= 0
        return out
    }

    /// The name as a formula writes it.
    nonisolated static func quoted(_ name: String) -> String {
        name.allSatisfy { $0.isLetter || $0.isNumber } ? name : "'" + name.replacingOccurrences(of: "'", with: "''") + "'"
    }
}

nonisolated struct Workbook: Sendable {
    var title: String
    var author: String
    var sheets: [WorkbookSheet]

    nonisolated func data() -> Data {
        var zip = ZipWriter()
        var styles = StyleTable(), strings = StringTable()
        let xml = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"
        let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let package = "http://schemas.openxmlformats.org/package/2006"
        func rels(_ items: [(type: String, target: String)]) -> String {
            xml + "<Relationships xmlns=\"\(package)/relationships\">"
                + items.enumerated().map { i, r in "<Relationship Id=\"rId\(i + 1)\" Type=\"\(r.type)\" Target=\"\(r.target)\"/>" }.joined() + "</Relationships>"
        }

        var types = "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Default Extension=\"png\" ContentType=\"image/png\"/>"
        func type(_ part: String, _ kind: String) { types += "<Override PartName=\"/\(part)\" ContentType=\"application/vnd.openxmlformats-\(kind)+xml\"/>" }

        // MARK: Sheets
        var drawings = 0, pictures = 0
        for (i, sheet) in sheets.enumerated() {
            let part = "xl/worksheets/sheet\(i + 1).xml"
            var drawing = ""
            if !sheet.images.isEmpty {
                drawings += 1
                drawing = "<drawing r:id=\"rId1\"/>"
                var anchors = "", media: [(type: String, target: String)] = []
                for image in sheet.images {
                    pictures += 1
                    zip.add("xl/media/image\(pictures).png", image.png, compress: false)
                    media.append((rel + "/image", "../media/image\(pictures).png"))
                    let px = 9525, n = media.count, place = sheet.place(image)
                    func corner(_ tag: String, _ c: WorkbookSheet.Corner) -> String {
                        "<xdr:\(tag)><xdr:col>\(c.column)</xdr:col><xdr:colOff>\(c.x * px)</xdr:colOff><xdr:row>\(c.row)</xdr:row><xdr:rowOff>\(c.y * px)</xdr:rowOff></xdr:\(tag)>"
                    }
                    // Both corners are given, because Quick Look on a phone doesn't place a picture that has only one.
                    anchors += "<xdr:twoCellAnchor editAs=\"oneCell\">" + corner("from", place.from) + corner("to", place.to)
                        + "<xdr:pic><xdr:nvPicPr><xdr:cNvPr id=\"\(n + 1)\" name=\"\(Self.escape(image.name))\" descr=\"\(Self.escape(image.name))\"/><xdr:cNvPicPr><a:picLocks noChangeAspect=\"1\"/></xdr:cNvPicPr></xdr:nvPicPr>"
                        + "<xdr:blipFill><a:blip r:embed=\"rId\(n)\"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:xfrm><a:off x=\"\(place.left * px)\" y=\"\(place.top * px)\"/><a:ext cx=\"\(image.width * px)\" cy=\"\(image.height * px)\"/></a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:twoCellAnchor>"
                }
                zip.add("xl/drawings/drawing\(drawings).xml", xml + "<xdr:wsDr xmlns:xdr=\"http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing\" xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:r=\"\(rel)\">\(anchors)</xdr:wsDr>")
                zip.add("xl/drawings/_rels/drawing\(drawings).xml.rels", rels(media))
                zip.add("xl/worksheets/_rels/sheet\(i + 1).xml.rels", rels([(rel + "/drawing", "../drawings/drawing\(drawings).xml")]))
                type("xl/drawings/drawing\(drawings).xml", "officedocument.drawing")
            }
            zip.add(part, xml + Self.sheetXML(sheet, isFirst: i == 0, main: main, rel: rel, drawing: drawing, styles: &styles, strings: &strings))
            type(part, "officedocument.spreadsheetml.worksheet")
        }

        // MARK: Workbook
        var names = ""
        for (i, s) in sheets.enumerated() {
            guard let f = s.filter else { continue }
            let name = Self.escape(WorkbookSheet.quoted(s.name))
            names += "<definedName name=\"_xlnm._FilterDatabase\" localSheetId=\"\(i)\" hidden=\"1\">\(name)!\(WorkbookSheet.ref(f.first, 0, fixed: true)):\(WorkbookSheet.ref(f.last, f.columns - 1, fixed: true))</definedName>"
        }
        for (i, s) in sheets.enumerated() {
            guard let f = s.filter else { continue }
            // The header row is printed on every page.
            names += "<definedName name=\"_xlnm.Print_Titles\" localSheetId=\"\(i)\">\(Self.escape(WorkbookSheet.quoted(s.name)))!$\(f.first + 1):$\(f.first + 1)</definedName>"
        }
        zip.add("xl/workbook.xml", xml + "<workbook xmlns=\"\(main)\" xmlns:r=\"\(rel)\"><bookViews><workbookView xWindow=\"0\" yWindow=\"0\" windowWidth=\"28800\" windowHeight=\"18000\"/></bookViews><sheets>"
            + sheets.enumerated().map { i, s in "<sheet name=\"\(Self.escape(s.name))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>" }.joined()
            + "</sheets>" + (names.isEmpty ? "" : "<definedNames>\(names)</definedNames>") + "<calcPr calcId=\"191029\" fullCalcOnLoad=\"1\"/></workbook>")
        zip.add("xl/_rels/workbook.xml.rels", rels(sheets.indices.map { (rel + "/worksheet", "worksheets/sheet\($0 + 1).xml") } + [(rel + "/styles", "styles.xml"), (rel + "/sharedStrings", "sharedStrings.xml")]))
        zip.add("xl/styles.xml", xml + styles.xml(main))
        zip.add("xl/sharedStrings.xml", xml + strings.xml(main))
        type("xl/workbook.xml", "officedocument.spreadsheetml.sheet.main")
        type("xl/styles.xml", "officedocument.spreadsheetml.styles")
        type("xl/sharedStrings.xml", "officedocument.spreadsheetml.sharedStrings")

        let stamp = Date.now.formatted(.iso8601)
        zip.add("docProps/core.xml", xml + "<cp:coreProperties xmlns:cp=\"\(package)/metadata/core-properties\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:dcterms=\"http://purl.org/dc/terms/\" xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\"><dc:title>\(Self.escape(title))</dc:title><dc:creator>\(Self.escape(author))</dc:creator><dcterms:created xsi:type=\"dcterms:W3CDTF\">\(stamp)</dcterms:created></cp:coreProperties>")
        type("docProps/core.xml", "package.core-properties")
        zip.add("_rels/.rels", rels([(rel + "/officeDocument", "xl/workbook.xml"), (package + "/relationships/metadata/core-properties", "docProps/core.xml")]))
        zip.add("[Content_Types].xml", xml + "<Types xmlns=\"\(package)/content-types\">\(types)</Types>")
        return zip.finish()
    }

    private nonisolated static func sheetXML(_ s: WorkbookSheet, isFirst: Bool, main: String, rel: String, drawing: String,
                                             styles: inout StyleTable, strings: inout StringTable) -> String {
        var x = "<worksheet xmlns=\"\(main)\" xmlns:r=\"\(rel)\"><sheetPr>" + (s.tab.map { "<tabColor rgb=\"\(rgb($0))\"/>" } ?? "") + "<pageSetUpPr fitToPage=\"1\"/></sheetPr>"
        let across = s.cells.map(\.count).max() ?? 1
        x += "<dimension ref=\"A1:\(WorkbookSheet.ref(max(s.cells.count, 1) - 1, max(across, 1) - 1))\"/>"
        x += "<sheetViews><sheetView" + (s.showsGrid ? "" : " showGridLines=\"0\"") + (isFirst ? " tabSelected=\"1\"" : "") + " workbookViewId=\"0\">"
        if s.frozenRows > 0 || s.frozenColumns > 0 {
            let pane = s.frozenColumns > 0 ? "bottomRight" : "bottomLeft"
            x += "<pane" + (s.frozenColumns > 0 ? " xSplit=\"\(s.frozenColumns)\"" : "") + " ySplit=\"\(s.frozenRows)\" topLeftCell=\"\(WorkbookSheet.ref(s.frozenRows, s.frozenColumns))\" activePane=\"\(pane)\" state=\"frozen\"/><selection pane=\"\(pane)\"/>"
        }
        x += "</sheetView></sheetViews><sheetFormatPr defaultRowHeight=\"\(WorkbookSheet.rowHeight)\"/><cols>"
        // The file counts the 5 pixels around the characters as part of the width.
        for (i, w) in s.widths.enumerated() { x += "<col min=\"\(i + 1)\" max=\"\(i + 1)\" width=\"\((w * 7 + 5) / 7)\" customWidth=\"1\"/>" }
        x += "</cols><sheetData>"
        for (r, row) in s.cells.enumerated() {
            if row.isEmpty, s.heights[r] == nil { continue }
            x += "<row r=\"\(r + 1)\"" + (s.heights[r].map { " ht=\"\($0)\" customHeight=\"1\"" } ?? "") + ">"
            for (c, cell) in row.enumerated() {
                guard let cell else { continue }
                let head = "<c r=\"\(WorkbookSheet.ref(r, c))\" s=\"\(styles.index(cell.style))\""
                switch cell.value {
                case .blank: x += head + "/>"
                case .text(let t): x += head + " t=\"s\"><v>\(strings.index(t))</v></c>"
                case .number(let n): x += head + "><v>\(n)</v></c>"
                case .fraction(let f): x += head + "><v>\(f)</v></c>"
                case .money(let p): x += head + "><v>\(Money.plain(p))</v></c>"
                case .date(let d): x += head + "><v>\(serial(d))</v></c>"
                case .formula(let f, let now):
                    switch now {
                    case .money(let p): x += head + "><f>\(escape(f))</f><v>\(Money.plain(p))</v></c>"
                    case .fraction(let n): x += head + "><f>\(escape(f))</f><v>\(n)</v></c>"
                    case .text(let t): x += head + " t=\"str\"><f>\(escape(f))</f><v>\(escape(t))</v></c>"
                    }
                }
            }
            x += "</row>"
        }
        x += "</sheetData>"
        if let f = s.filter { x += "<autoFilter ref=\"\(WorkbookSheet.ref(f.first, 0)):\(WorkbookSheet.ref(f.last, f.columns - 1))\"/>" }
        x += "<pageMargins left=\"0.5\" right=\"0.5\" top=\"0.5\" bottom=\"0.5\" header=\"0.3\" footer=\"0.3\"/>"
        // A4, as wide as one page and as long as it needs to be.
        x += "<pageSetup paperSize=\"9\" fitToHeight=\"0\" orientation=\"\(s.landscape ? "landscape" : "portrait")\"/>"
        return x + drawing + "</worksheet>"
    }

    /// Excel counts days from 30 December 1899.
    nonisolated static func serial(_ d: Date) -> Int {
        let local = Calendar.current.dateComponents([.year, .month, .day], from: d)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        guard let day = utc.date(from: local), let zero = utc.date(from: DateComponents(year: 1899, month: 12, day: 30)) else { return 0 }
        return utc.dateComponents([.day], from: zero, to: day).day ?? 0
    }

    fileprivate nonisolated static func rgb(_ hex: Int) -> String { String(format: "FF%06X", hex) }

    /// Text that is safe inside XML. Control characters aren't allowed there at all.
    fileprivate nonisolated static func escape(_ s: String) -> String {
        var out = ""
        for u in s.unicodeScalars {
            switch u {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "\t", "\n": out.unicodeScalars.append(u)
            default: if u.value >= 0x20, u.value != 0xFFFE, u.value != 0xFFFF { out.unicodeScalars.append(u) }
            }
        }
        return out
    }
}

// MARK: - Parts that are stored once

private nonisolated struct StringTable {
    private var order: [String] = [], places: [String: Int] = [:], uses = 0

    nonisolated mutating func index(_ s: String) -> Int {
        uses += 1
        if let i = places[s] { return i }
        places[s] = order.count
        order.append(s)
        return order.count - 1
    }

    nonisolated func xml(_ main: String) -> String {
        "<sst xmlns=\"\(main)\" count=\"\(uses)\" uniqueCount=\"\(order.count)\">"
            + order.map { s in
                // Spaces at the ends are only kept when the file asks for it.
                let edge = s.first?.isWhitespace == true || s.last?.isWhitespace == true
                return "<si><t\(edge ? " xml:space=\"preserve\"" : "")>\(Workbook.escape(String(s.prefix(32_000))))</t></si>"
            }.joined() + "</sst>"
    }
}

private nonisolated struct StyleTable {
    /// A list where each different piece of XML has one place.
    struct Pool {
        var items: [String]
        nonisolated mutating func index(_ s: String) -> Int {
            if let i = items.firstIndex(of: s) { return i }
            items.append(s)
            return items.count - 1
        }
        nonisolated func xml(_ tag: String) -> String { "<\(tag) count=\"\(items.count)\">\(items.joined())</\(tag)>" }
    }

    private var known: [CellStyle: Int] = [:]
    private var fonts = Pool(items: ["<font><sz val=\"10\"/><name val=\"Arial\"/></font>"])
    // The first two fills are fixed by the format.
    private var fills = Pool(items: ["<fill><patternFill patternType=\"none\"/></fill>", "<fill><patternFill patternType=\"gray125\"/></fill>"])
    private var borders = Pool(items: ["<border><left/><right/><top/><bottom/><diagonal/></border>"])
    private var formats = Pool(items: [])
    private var cells = Pool(items: ["<xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/>"])

    nonisolated mutating func index(_ s: CellStyle) -> Int {
        if let i = known[s] { return i }
        let font = fonts.index("<font>" + (s.bold ? "<b/>" : "") + "<sz val=\"\(s.size)\"/>" + (s.color.map { "<color rgb=\"\(Workbook.rgb($0))\"/>" } ?? "") + "<name val=\"\(Workbook.escape(s.font))\"/></font>")
        let fill = s.fill.map { fills.index("<fill><patternFill patternType=\"solid\"><fgColor rgb=\"\(Workbook.rgb($0))\"/><bgColor indexed=\"64\"/></patternFill></fill>") } ?? 0
        func edge(_ tag: String, _ e: CellStyle.Edge?) -> String { e.map { "<\(tag) style=\"\($0.weight.rawValue)\"><color rgb=\"\(Workbook.rgb($0.color))\"/></\(tag)>" } ?? "<\(tag)/>" }
        let border = borders.index("<border><left/><right/>\(edge("top", s.top))\(edge("bottom", s.bottom))<diagonal/></border>")
        // Numbers below 164 are formats built into Excel.
        let format = s.format.map { 164 + formats.index($0) } ?? 0
        let align = "<alignment" + (s.align.map { " horizontal=\"\($0.rawValue)\"" } ?? (s.indent > 0 ? " horizontal=\"left\"" : "")) + " vertical=\"center\"" + (s.indent > 0 ? " indent=\"\(s.indent)\"" : "") + "/>"
        let i = cells.index("<xf numFmtId=\"\(format)\" fontId=\"\(font)\" fillId=\"\(fill)\" borderId=\"\(border)\" xfId=\"0\" applyNumberFormat=\"1\" applyFont=\"1\" applyFill=\"1\" applyBorder=\"1\" applyAlignment=\"1\">\(align)</xf>")
        known[s] = i
        return i
    }

    nonisolated func xml(_ main: String) -> String {
        let codes = formats.items.enumerated().map { "<numFmt numFmtId=\"\(164 + $0)\" formatCode=\"\(Workbook.escape($1))\"/>" }.joined()
        return "<styleSheet xmlns=\"\(main)\">" + (codes.isEmpty ? "" : "<numFmts count=\"\(formats.items.count)\">\(codes)</numFmts>")
            + fonts.xml("fonts") + fills.xml("fills") + borders.xml("borders")
            + "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>" + cells.xml("cellXfs")
            + "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles></styleSheet>"
    }
}

// MARK: - Zip

/// The container of an .xlsx file.
nonisolated struct ZipWriter {
    private var out = Data(), directory = Data(), count = 0

    nonisolated init() {}

    nonisolated mutating func add(_ name: String, _ text: String) { add(name, Data(text.utf8), compress: true) }

    nonisolated mutating func add(_ name: String, _ data: Data, compress: Bool) {
        let packed = compress ? Self.deflate(data) : nil
        let body = packed ?? data, path = Data(name.utf8), offset = out.count
        // What both the entry and the directory say: version, flags (UTF-8 names), method, time, date (1 Jan 2026), check, sizes, name length.
        var about = Data()
        about.append16(20); about.append16(0x0800); about.append16(packed == nil ? 0 : 8); about.append16(0); about.append16((2026 - 1980) << 9 | 1 << 5 | 1)
        about.append32(Self.crc(data)); about.append32(UInt32(body.count)); about.append32(UInt32(data.count))
        about.append16(UInt16(path.count)); about.append16(0)

        out.append32(0x0403_4B50); out.append(about); out.append(path); out.append(body)
        directory.append32(0x0201_4B50); directory.append16(20); directory.append(about)
        directory.append16(0); directory.append16(0); directory.append16(0); directory.append32(0); directory.append32(UInt32(offset)); directory.append(path)
        count += 1
    }

    nonisolated func finish() -> Data {
        var file = out
        file.append(directory)
        file.append32(0x0605_4B50); file.append16(0); file.append16(0); file.append16(UInt16(count)); file.append16(UInt16(count))
        file.append32(UInt32(directory.count)); file.append32(UInt32(out.count)); file.append16(0)
        return file
    }

    /// nil when it wouldn't get smaller.
    private nonisolated static func deflate(_ data: Data) -> Data? {
        guard data.count > 64 else { return nil }
        var packed = Data(count: data.count)
        let size = packed.withUnsafeMutableBytes { to in
            data.withUnsafeBytes { from -> Int in
                guard let to = to.bindMemory(to: UInt8.self).baseAddress, let from = from.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_encode_buffer(to, data.count, from, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        return size > 0 ? packed.prefix(size) : nil
    }

    private static let table: [UInt32] = (0..<256).map { i in
        (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }

    nonisolated static func crc(_ data: Data) -> UInt32 {
        ~data.reduce(~UInt32(0)) { c, byte in table[Int((c ^ UInt32(byte)) & 0xFF)] ^ (c >> 8) }
    }
}

private extension Data {
    nonisolated mutating func append16(_ n: UInt16) { append(UInt8(n & 0xFF)); append(UInt8(n >> 8)) }
    nonisolated mutating func append32(_ n: UInt32) { append16(UInt16(n & 0xFFFF)); append16(UInt16(n >> 16)) }
}
