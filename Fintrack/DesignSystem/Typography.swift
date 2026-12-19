import SwiftUI

/// Text styles. Amounts use SF Pro Rounded with monospaced digits so numbers
/// don't jump while typing; everything else uses SF Pro.
enum Typography {
    /// The big "How much?" amount on Quick Add.
    static let amountHero = Font.system(size: 64, weight: .medium, design: .rounded).monospacedDigit()
    /// Amounts in rows and cards.
    static let amount = Font.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()
    /// Screen titles such as "History".
    static let screenTitle = Font.system(size: 34, weight: .bold)
    static let headline = Font.system(size: 17, weight: .semibold)
    static let body = Font.system(size: 17)
    static let caption = Font.system(size: 13)
    /// Small capitals for section headers ("TODAY").
    static let sectionLabel = Font.system(size: 12, weight: .semibold)
}
