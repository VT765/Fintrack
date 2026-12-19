import Foundation
import Testing
@testable import FintrackCore

@Suite("Paise")
struct PaiseTests {
    @Test func rupeesInitStoresPaise() {
        #expect(Paise(rupees: 150).value == 15_000)
        #expect(Paise(rupees: 0) == .zero)
    }

    @Test func integerLiteralIsPaise() {
        let amount: Paise = 15_050
        #expect(amount.rupeePart == 150)
        #expect(amount.paisePart == 50)
    }

    @Test func arithmeticIsExact() {
        // 0.1 + 0.2 style drift cannot happen with integers.
        let tenPaise: Paise = 10
        let twentyPaise: Paise = 20
        #expect(tenPaise + twentyPaise == 30)
        #expect((1...1_000).map { _ in Paise(1) }.sum() == Paise(1_000))
    }

    @Test func negativeParts() {
        let amount: Paise = -15_050
        #expect(amount.isNegative)
        #expect(amount.rupeePart == -150)
        #expect(amount.paisePart == 50)
        #expect(amount.magnitude == 15_050)
    }

    @Test func compoundAssignment() {
        var total = Paise.zero
        total += Paise(rupees: 500)
        total -= Paise(rupees: 120)
        #expect(total == Paise(rupees: 380))
    }

    @Test func codableRoundTripKeepsValue() throws {
        let original: Paise = 18_819_553
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(Paise.self, from: data)
        #expect(decoded == original)
    }
}
