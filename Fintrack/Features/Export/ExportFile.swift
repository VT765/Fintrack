import SwiftUI

enum ExportFormat: String, CaseIterable {
    case excel, pdf, csv

    var title: String {
        switch self {
        case .excel: "Excel"
        case .pdf: "PDF"
        case .csv: "CSV"
        }
    }

    var symbol: String {
        switch self {
        case .excel: "tablecells"
        case .pdf: "doc.richtext"
        case .csv: "text.alignleft"
        }
    }

    var fileExtension: String { self == .excel ? "xlsx" : rawValue }
}

/// Makes the file and puts it where the share sheet can pick it up.
enum ExportFile {
    static func make(_ format: ExportFormat, report: ExportReport, branded: Bool) async throws -> URL {
        let data: Data
        switch format {
        case .excel:
            let art = branded ? ExportArt.excel() : nil
            data = await Task.detached { ExportWorkbook(report: report, art: art).data() }.value
        case .csv:
            data = await Task.detached { ExportCSV.data(report) }.value
        case .pdf:
            data = try await pdf(report, branded: branded)
        }
        // One file at a time: an old export is not left lying in the temporary folder.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Export", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(report.fileName).appendingPathExtension(format.fileExtension)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    enum Problem: Error { case noPage }

    private static func pdf(_ report: ExportReport, branded: Bool) async throws -> Data {
        let out = NSMutableData()
        var box = CGRect(origin: .zero, size: Paper.size)
        let about = [kCGPDFContextTitle: report.fileName, kCGPDFContextCreator: branded ? "Fintrack" : ""] as CFDictionary
        guard let consumer = CGDataConsumer(data: out), let context = CGContext(consumer: consumer, mediaBox: &box, about) else { throw Problem.noPage }
        let plan = ReportPlan(report, branded: branded), look = ReportLook(branded: branded)
        for number in plan.pages.indices {
            let renderer = ImageRenderer(content: ReportPage(report: report, look: look, plan: plan, number: number))
            // Text and lines stay sharp at any size; this only lets hairlines sit between two points.
            renderer.scale = 4
            renderer.render { _, draw in
                context.beginPDFPage(nil)
                draw(context)
                context.endPDFPage()
            }
            // A long report has many pages. The screen stays alive between them.
            await Task.yield()
        }
        context.closePDF()
        return out as Data
    }
}

/// The pictures an Excel file carries, drawn from the app's own logo.
enum ExportArt {
    static func excel() -> ExportWorkbook.Art? {
        guard let logo = png(BrandMark(size: 36).padding(2), scale: 4),
              let rosette = png(PrintedRosette(opacity: 0.5, lineWidth: 0.7).frame(width: 158, height: 158).padding(1), scale: 3) else { return nil }
        return .init(logo: logo.data, logoSize: logo.size, rosette: rosette.data)
    }

    private static func png(_ view: some View, scale: CGFloat) -> (data: Data, size: CGSize)? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.uiImage, let data = image.pngData() else { return nil }
        return (data, image.size)
    }
}
