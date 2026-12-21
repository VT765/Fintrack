import Foundation
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Category icons are SF Symbol names (line style), drawn in the category's
/// colour on a soft tinted tile. Older data may still hold an emoji: it is
/// switched to a symbol at launch (`Seed.migrateIcons`) and, until then or if
/// it has no match, drawn as text.
enum CategoryIcon {
    /// The icon to use when a category has none.
    static let fallback = "sparkles"

    /// True when `icon` names an SF Symbol (emoji are drawn as text).
    static func isSymbol(_ icon: String) -> Bool {
        guard !icon.isEmpty, icon.unicodeScalars.allSatisfy({ $0.isASCII }) else { return false }
        if let known = cache[icon] { return known }
        #if canImport(UIKit)
        let found = UIImage(systemName: icon) != nil
        #else
        let found = NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil
        #endif
        cache[icon] = found
        return found
    }
    private static var cache: [String: Bool] = [:]

    /// Emoji used by the old seed and the old icon picker, and the symbol that replaces each.
    static let emojiToSymbol: [String: String] = [
        // Spending
        "🍔": "fork.knife", "🛒": "cart", "🚕": "car", "🏍️": "motorcycle", "🏍": "motorcycle",
        "🛍️": "bag", "🛍": "bag", "💊": "cross.case", "💇": "scissors", "🎬": "film",
        "📺": "play.rectangle", "💡": "lightbulb", "🏠": "house", "📚": "graduationcap",
        "🏦": "building.columns", "📈": "chart.line.uptrend.xyaxis", "🎁": "gift", "💼": "briefcase",
        "🧾": "doc.text", "✨": "sparkles",
        // Income
        "💰": "banknote", "💻": "laptopcomputer", "🏢": "building.2", "🏘️": "key", "🏘": "key",
        "↩️": "arrow.uturn.backward", "💵": "indianrupeesign",
        // Old picker
        "🏷️": "tag", "🏷": "tag", "☕️": "cup.and.saucer", "☕": "cup.and.saucer", "🍕": "takeoutbag.and.cup.and.straw",
        "🚌": "bus", "⛽️": "fuelpump", "⛽": "fuelpump", "🎮": "gamecontroller", "🐶": "pawprint",
        "👶": "figure.and.child.holdinghands", "🏋️": "dumbbell", "🏋": "dumbbell", "✈️": "airplane", "✈": "airplane",
        "🎓": "graduationcap", "💐": "leaf", "🧴": "drop", "📦": "shippingbox", "🧹": "house",
        "🎵": "music.note", "🍺": "wineglass", "🏥": "stethoscope", "📱": "iphone",
    ]

    /// Symbols offered when making or editing a category.
    static let choices: [String] = [
        "fork.knife", "cup.and.saucer", "takeoutbag.and.cup.and.straw", "cart", "basket",
        "car", "bus", "tram", "airplane", "motorcycle", "fuelpump",
        "bag", "tshirt", "shoe", "handbag", "iphone", "laptopcomputer",
        "cross.case", "pills", "stethoscope", "dumbbell", "heart", "scissors", "comb",
        "film", "gamecontroller", "music.note", "tv", "play.rectangle", "camera",
        "lightbulb", "bolt", "flame", "drop", "wifi", "house", "key", "wrench.and.screwdriver", "hammer",
        "graduationcap", "book", "building.columns", "creditcard", "banknote", "indianrupeesign",
        "chart.line.uptrend.xyaxis", "percent", "gift", "leaf", "pawprint", "figure.and.child.holdinghands",
        "person.2", "briefcase", "building.2", "doc.text", "receipt", "shippingbox", "tag", "sparkles",
    ]

    /// The symbol for an old emoji, if there is one.
    static func symbol(forEmoji emoji: String) -> String? {
        emojiToSymbol[emoji] ?? emojiToSymbol[emoji.replacingOccurrences(of: "\u{FE0F}", with: "")]
    }
}
