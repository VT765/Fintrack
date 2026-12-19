import Testing
@testable import FintrackCore

@Suite("RupeeFormat")
struct RupeeFormatTests {
    @Test(arguments: [
        (0, "0"),
        (999, "999"),
        (1_000, "1,000"),
        (99_999, "99,999"),
        (1_00_000, "1,00,000"),
        (1_88_195, "1,88,195"),
        (12_34_567, "12,34,567"),
        (1_00_00_000, "1,00,00,000"),
        (99_99_99_999, "99,99,99,999"),
    ])
    func indianGrouping(number: Int, expected: String) {
        #expect(RupeeFormat.grouped(number) == expected)
    }

    @Test func autoDecimalsHidesZeroPaise() {
        #expect(Paise(rupees: 150).formatted() == "₹150")
        #expect(Paise(15_050).formatted() == "₹150.50")
        #expect(Paise(15_005).formatted() == "₹150.05")
    }

    @Test func screenshotValues() {
        // Values from the Tappy reference screenshot.
        #expect(Paise(18_819_553).formatted() == "₹1,88,195.53")
        #expect(Paise(20_367_156).formatted() == "₹2,03,671.56")
    }

    @Test func alwaysDecimals() {
        #expect(Paise(rupees: 150).formatted(.always) == "₹150.00")
        #expect(Paise.zero.formatted(.always) == "₹0.00")
    }

    @Test func neverDecimalsRoundsHalfAwayFromZero() {
        #expect(Paise(15_049).formatted(.never) == "₹150")
        #expect(Paise(15_050).formatted(.never) == "₹151")
        #expect(Paise(-15_050).formatted(.never) == "-₹151")
    }

    @Test func signs() {
        #expect(RupeeFormat.string(Paise(rupees: -2_457)) == "-₹2,457")
        #expect(RupeeFormat.string(Paise(rupees: 3_000), plusSign: true) == "+₹3,000")
        #expect(RupeeFormat.string(.zero, plusSign: true) == "₹0")
    }

    @Test func withoutSymbol() {
        #expect(RupeeFormat.string(Paise(rupees: 1_100), symbol: false) == "1,100")
    }
}
