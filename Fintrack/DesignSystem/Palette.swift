import Foundation

/// The app's raw colour values, and the maths that keeps text readable on them.
///
/// The app is black, white and grey. Four colours have one job each and turn up only
/// where that job does: red removes or warns, blue edits, green is money coming in and
/// orange needs attention. Charts are the exception: there a category has its own
/// colour, so it can be found again between the ring and the list. There is no SwiftUI
/// here, so `Tools/ContrastCheck` tests these very numbers.
nonisolated enum Palette {
    // Ground, darkest to lightest.
    static let background = 0x0D0D0D
    static let surface = 0x161616
    static let elevated = 0x212121
    static let raised = 0x2B2B2B

    // Text on the ground. Each is at least 4.5:1 on background, surface and elevated.
    static let text = 0xFAFAFA
    static let textSecondary = 0xB4B4B4
    static let textTertiary = 0x8F8F8F

    /// Text on white and on the bright colours.
    static let ink = 0x0D0D0D

    /// The grey between white and the ground: the middle part of a bar, a switch that is
    /// off, and swipe buttons that have no colour of their own.
    static let quiet = 0x6E6E6E

    // Number keys: a black block whose sides catch the light.
    static let keyFace = 0x1A1A1A
    static let keyRight = 0x4A4A4A
    static let keyBottom = 0x333333

    // The four colours, as text and icons, or as a fill with ink on it.
    static let red = 0xF2604D
    static let blue = 0x7AA2FF
    static let green = 0x06C270
    static let orange = 0xFF8744

    // The same red and blue for swipe buttons, whose labels the system draws in white.
    static let deepRed = 0xC93A28
    static let deepBlue = 0x2F5FD0

    /// The system calendar writes white on this for the chosen day, and draws its arrows
    /// and today's number in it. It has to work both ways, so it sits in the middle.
    static let calendar = 0x7C7C7C

    /// Exported files are white, to be read and printed anywhere. The app's own green and
    /// orange are made for black and are too pale there, so paper has deeper ones.
    enum Paper {
        static let ink = 0x0D0D0D
        static let grey = 0x5F5F5F
        /// Bars and dashes that only fill a place.
        static let quiet = 0x949494
        static let line = 0xDEDEDE
        static let tile = 0xF1F1F1
        static let green = 0x067A48
        static let orange = 0xB4490F
    }

    static let grounds = [background, surface, elevated]
    static let brights = [red, blue, green, orange]
    static let swipes = [deepRed, deepBlue, quiet]
}

extension Palette {
    /// Several of the default categories share a hue (Groceries and Investments are
    /// the same green), which makes them one blob in a chart. Those are drawn in a
    /// neighbouring colour. Only the drawing changes, not what is stored.
    nonisolated static func distinctCategory(_ hex: Int) -> Int {
        switch hex {
        case 0x34C759: 0x2CC9B5   // Investments, Interest: teal, next to Groceries' green
        case 0xFF375F: 0xFF5FB0   // Shopping: pink, next to Health's red
        case 0xFF6482: 0xE58CF0   // Gifts: orchid, next to both
        case 0x32ADE6: 0x7FA8FF   // Education: periwinkle, next to Subscriptions' sky
        default: hex
        }
    }
}

/// An sRGB colour with the two things design needs from it: contrast against
/// another colour (WCAG), and lightness and hue as the eye sees them (OKLCH).
nonisolated struct RGB: Equatable, Hashable, Sendable {
    var r: Double, g: Double, b: Double

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    init(_ hex: Int) {
        self.init(r: Double((hex >> 16) & 0xFF) / 255, g: Double((hex >> 8) & 0xFF) / 255, b: Double(hex & 0xFF) / 255)
    }

    // MARK: Contrast

    private static func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    private static func encoded(_ c: Double) -> Double {
        let v = max(0, min(1, c))
        return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
    }

    var luminance: Double { 0.2126 * Self.linear(r) + 0.7152 * Self.linear(g) + 0.0722 * Self.linear(b) }

    /// 1 (identical) to 21 (black on white). Text needs 4.5, icons and large text 3.
    func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Ink or white, whichever is easier to read on this colour.
    var readableLabel: RGB {
        let ink = RGB(Palette.ink), white = RGB(0xFFFFFF)
        return contrast(with: ink) >= contrast(with: white) ? ink : white
    }

    // MARK: Lightness, strength, hue

    /// (lightness 0…1, chroma 0…~0.37, hue in radians)
    var oklch: (l: Double, c: Double, h: Double) {
        let R = Self.linear(r), G = Self.linear(g), B = Self.linear(b)
        let l = cbrt(0.4122214708 * R + 0.5363325363 * G + 0.0514459929 * B)
        let m = cbrt(0.2119034982 * R + 0.6806995451 * G + 0.1073969566 * B)
        let s = cbrt(0.0883024619 * R + 0.2817188376 * G + 0.6299787005 * B)
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, (a * a + b * b).squareRoot(), atan2(b, a))
    }

    /// How different two colours look (OKLab distance × 100).
    func distance(to other: RGB) -> Double {
        let p = oklch, q = other.oklch
        let da = p.c * cos(p.h) - q.c * cos(q.h), db = p.c * sin(p.h) - q.c * sin(q.h), dl = p.l - q.l
        return 100 * (dl * dl + da * da + db * db).squareRoot()
    }

    init(l: Double, c: Double, h: Double) {
        let a = c * cos(h), b = c * sin(h)
        let L = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
        let M = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
        let S = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
        self.init(r: Self.encoded(4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S),
                  g: Self.encoded(-1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S),
                  b: Self.encoded(-0.0041960863 * L - 0.7034186147 * M + 1.7076147010 * S))
    }

    /// The same hue, made light enough to sit beside the bright colours. Category
    /// colours are the user's own data and can be anything (some are too dark for the
    /// ground); this keeps what makes them different and fixes the rest.
    var brightened: RGB {
        let o = oklch
        let t = max(0, min(1, (o.l - 0.5) / 0.45))
        return RGB(l: 0.73 + 0.14 * t, c: min(o.c, 0.17), h: o.h)
    }

    /// The same colour with less light on it: the sides of a block.
    func shaded(_ light: Double) -> RGB { RGB(r: r * light, g: g * light, b: b * light) }
}
