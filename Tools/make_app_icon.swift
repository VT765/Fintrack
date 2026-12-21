#!/usr/bin/env swift
// Renders the Fintrack app icon (1024×1024) in three appearances.
// Usage: swift Tools/make_app_icon.swift <output-dir>
//
// The mark is the rupee sign from the FINT₹ACK wordmark: a white ₹ in the
// system font (semibold, expanded width, like `LogoMark` in the app) on a
// graphite-to-black tile.

import AppKit
import CoreGraphics
import CoreText

let size: CGFloat = 1024
let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

/// The ₹ glyph as a path, centred in the icon. CoreGraphics' y axis points up.
func rupeePath() -> CGPath {
    var font = NSFont.systemFont(ofSize: size * 0.68, weight: .semibold)
    let expanded = font.fontDescriptor.addingAttributes([
        .traits: [NSFontDescriptor.TraitKey.width: 0.2, NSFontDescriptor.TraitKey.weight: NSFont.Weight.semibold.rawValue],
    ])
    font = NSFont(descriptor: expanded, size: font.pointSize) ?? font

    let line = CTLineCreateWithAttributedString(
        NSAttributedString(string: "₹", attributes: [.font: font]))
    let runs = CTLineGetGlyphRuns(line) as! [CTRun]
    let path = CGMutablePath()
    for run in runs {
        let attrs = CTRunGetAttributes(run) as NSDictionary
        let runFont = attrs[kCTFontAttributeName] as! CTFont
        let count = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: count)
        var positions = [CGPoint](repeating: .zero, count: count)
        CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
        CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
        for (g, p) in zip(glyphs, positions) {
            if let gp = CTFontCreatePathForGlyph(runFont, g, nil) {
                path.addPath(gp, transform: CGAffineTransform(translationX: p.x, y: p.y))
            }
        }
    }
    // Centre the glyph's ink box in the icon.
    let box = path.boundingBoxOfPath
    var move = CGAffineTransform(translationX: (size - box.width) / 2 - box.minX,
                                 y: (size - box.height) / 2 - box.minY)
    return path.copy(using: &move)!
}

enum Variant { case light, dark, tinted }

func render(_ variant: Variant, to name: String) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8,
                        bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

    // Background: graphite at the top left, black at the bottom right.
    switch variant {
    case .light:
        let bg = CGGradient(colorsSpace: space,
                            colors: [rgb(0x2C2C2E), rgb(0x050505)] as CFArray,
                            locations: [0, 1])!
        ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])
    case .dark:
        break // iOS dark icons sit on a transparent background.
    case .tinted:
        ctx.setFillColor(rgb(0x000000))
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    }

    // The ₹: white, fading slightly to light grey toward the bottom.
    let mark = rupeePath()
    ctx.saveGState()
    ctx.addPath(mark)
    ctx.clip()
    let markGrad = CGGradient(colorsSpace: space,
                              colors: [rgb(0xFFFFFF), rgb(0xC7C7CC)] as CFArray,
                              locations: [0, 1])!
    let box = mark.boundingBoxOfPath
    ctx.drawLinearGradient(markGrad, start: CGPoint(x: box.midX, y: box.maxY),
                           end: CGPoint(x: box.midX, y: box.minY), options: [])
    ctx.restoreGState()

    let image = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: image)
    let data = rep.representation(using: .png, properties: [:])!
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    try! data.write(to: url)
    print("wrote \(url.path)")
}

render(.light, to: "AppIcon.png")
render(.dark, to: "AppIcon-Dark.png")
render(.tinted, to: "AppIcon-Tinted.png")
