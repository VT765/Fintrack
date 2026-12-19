import Testing
@testable import Fintrack

@Suite("AppTab")
struct AppTabTests {
    @Test func fiveTabsInSpecOrder() {
        #expect(AppTab.allCases == [.history, .home, .dues, .insights, .profile])
    }

    @Test func opensOnHome() {
        #expect(AppTab.launch == .home)
    }

    @Test func everyTabHasTitleAndIcon() {
        for tab in AppTab.allCases {
            #expect(!tab.title.isEmpty)
            #expect(!tab.systemImage.isEmpty)
        }
    }
}
