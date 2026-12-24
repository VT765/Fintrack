// Checks that every label in the palette can be read on what it is drawn on,
// including any colour a user might give a category. Run from the repo root:
//
//   xcrun swiftc -O -swift-version 6 -default-isolation MainActor -o /tmp/contrast Tools/ContrastCheck/main.swift \
//     Fintrack/DesignSystem/Palette.swift && /tmp/contrast

import Foundation

var failures = 0
var worst: [String: Double] = [:]

func check(_ group: String, _ name: @autoclosure () -> String, _ a: RGB, on b: RGB, atLeast needed: Double) {
    let c = a.contrast(with: b)
    worst[group] = min(worst[group] ?? 99, c)
    if c < needed {
        failures += 1
        if failures <= 20 { print("FAIL \(group): \(name()) is \(String(format: "%.2f", c)):1, needs \(needed):1") }
    }
}

func hex(_ v: Int) -> String { "#" + String(format: "%06X", v) }

/// `top` at `alpha` over `bottom`, the way a tinted tile is drawn.
func blend(_ top: RGB, _ alpha: Double, over bottom: RGB) -> RGB {
    RGB(r: top.r * alpha + bottom.r * (1 - alpha), g: top.g * alpha + bottom.g * (1 - alpha), b: top.b * alpha + bottom.b * (1 - alpha))
}

let ink = RGB(Palette.ink), white = RGB(0xFFFFFF)
/// How strong `Tone.tile` is.
let tile = 0.15

for ground in Palette.grounds {
    for text in [Palette.text, Palette.textSecondary, Palette.textTertiary] {
        check("Text on the ground", "\(hex(text)) on \(hex(ground))", RGB(text), on: RGB(ground), atLeast: 4.5)
    }
    for bright in Palette.brights {
        check("Bright colours as text", "\(hex(bright)) on \(hex(ground))", RGB(bright), on: RGB(ground), atLeast: 4.5)
    }
}
// Rows sit on the background or on a surface, and icons, tags and warnings on a tile.
for ground in [Palette.background, Palette.surface] {
    let grey = blend(RGB(Palette.textSecondary), tile, over: RGB(ground)), lit = blend(RGB(Palette.text), tile, over: RGB(ground))
    for text in [Palette.text, Palette.textSecondary] { check("Text on a tile", "\(hex(text)) on \(hex(ground))", RGB(text), on: grey, atLeast: 4.5) }
    check("Text on a tile", "white on a white tile", RGB(Palette.text), on: lit, atLeast: 4.5)
    check("Text on a tile", "a warning", RGB(Palette.orange), on: blend(RGB(Palette.orange), tile, over: RGB(ground)), atLeast: 4.5)
}
// Toasts and avatars; then keys, and the Dues totals, which are drawn on the same black.
for text in [Palette.text, Palette.textSecondary] { check("Toasts and avatars", hex(text), RGB(text), on: RGB(Palette.raised), atLeast: 4.5) }
for text in [Palette.text, Palette.textSecondary, Palette.green, Palette.orange] {
    check("Keys and totals", hex(text), RGB(text), on: RGB(Palette.keyFace), atLeast: 4.5)
}
for fill in Palette.brights + [Palette.text, Palette.textSecondary] {
    check("Ink on white and bright fills", hex(fill), ink, on: RGB(fill), atLeast: 4.5)
    if RGB(fill).readableLabel != ink { failures += 1; print("FAIL \(hex(fill)) would not get ink text") }
}
for fill in Palette.swipes { check("White on swipe fills", hex(fill), white, on: RGB(fill), atLeast: 4.5) }
// Not text, so 3:1: a switch that is off, and the grey part of a bar.
for ground in Palette.grounds { check("The quiet grey", "on \(hex(ground))", RGB(Palette.quiet), on: RGB(ground), atLeast: 3) }

// Parts that touch in one bar. 15 is where people with full colour vision start to mix
// two colours up; the difference in brightness is for everyone else.
for (a, b) in [(Palette.text, Palette.quiet), (Palette.quiet, Palette.green), (Palette.text, Palette.green), (Palette.green, Palette.orange)] {
    let d = RGB(a).distance(to: RGB(b))
    if d < 15 { failures += 1; print("FAIL \(hex(a)) and \(hex(b)) look alike: \(String(format: "%.1f", d)), needs 15") }
}

// The calendar's day numbers are large and bold and its arrows are icons, so 3:1 is enough.
check("The calendar's grey", "white on it", white, on: RGB(Palette.calendar), atLeast: 3)
check("The calendar's grey", "on a sheet", RGB(Palette.calendar), on: RGB(Palette.surface), atLeast: 3)

// Exported files: white paper, the grey row of totals, and the black header.
for text in [Palette.Paper.ink, Palette.Paper.grey, Palette.Paper.green, Palette.Paper.orange] { check("Text on paper", hex(text), RGB(text), on: white, atLeast: 4.5) }
check("Text on paper", "totals", RGB(Palette.Paper.ink), on: RGB(Palette.Paper.tile), atLeast: 4.5)
check("Text on paper", "grey on the header", RGB(Palette.textSecondary), on: RGB(Palette.background), atLeast: 4.5)
check("Grey bars on paper", "on white", RGB(Palette.Paper.quiet), on: white, atLeast: 3)

// Categories: every colour a user could store, in steps of 17 per channel.
for r in stride(from: 0, through: 255, by: 17) {
    for g in stride(from: 0, through: 255, by: 17) {
        for b in stride(from: 0, through: 255, by: 17) {
            let raw = r << 16 | g << 8 | b
            let c = RGB(raw).brightened
            check("Ink on category fills", hex(raw), ink, on: c, atLeast: 4.5)
            for ground in Palette.grounds {
                check("Category icons on their tile", "\(hex(raw)) on \(hex(ground))", c, on: blend(c, tile, over: RGB(ground)), atLeast: 3)
            }
        }
    }
}

for (group, value) in worst.sorted(by: { $0.key < $1.key }) {
    print(group.padding(toLength: 32, withPad: " ", startingAt: 0) + "lowest " + String(format: "%.1f", value) + ":1")
}
print(failures == 0 ? "All readable." : "\(failures) unreadable pairs.")
exit(failures == 0 ? 0 : 1)
