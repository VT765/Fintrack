import XCTest

final class LaunchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testOpensOnHomeWithZeroAmount() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["quickAdd.amount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["quickAdd.amount"].label, "₹0")
    }

    @MainActor
    func testAllFiveTabsExist() throws {
        let app = XCUIApplication()
        app.launch()
        for title in ["History", "Home", "Dues", "Insights", "Profile"] {
            XCTAssertTrue(app.tabBars.buttons[title].waitForExistence(timeout: 5), "Missing tab \(title)")
        }
    }
}
