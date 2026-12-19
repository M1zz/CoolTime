import XCTest

/// 고친 버그가 다시 깨지면 잡는다. 무료 한도(5개)가 차지 않은 설치에서 돈다.
final class RegressionTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(_ language: String = "ko", _ locale: String = "ko_KR", _ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                               "-hasCompletedOnboarding", "YES"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["plus.circle.fill"].waitForExistence(timeout: 20))
    }

    private func card(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
    }

    private func create(_ name: String) {
        app.buttons["plus.circle.fill"].tap()
        let field = app.textFields["이름"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText(name)
        app.buttons["추가"].firstMatch.tap()
        XCTAssertTrue(card(name).waitForExistence(timeout: 5))
    }

    private func delete(_ name: String) {
        card(name).press(forDuration: 1.5)
        XCTAssertTrue(app.buttons["삭제"].waitForExistence(timeout: 5), "길게 누른 메뉴에 삭제가 없음")
        app.buttons["삭제"].tap()
        XCTAssertTrue(card(name).waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// 아직 안 쓴 아이템도 지울 수 있고, 다시 켜도 없다.
    func testDeleteUnusedItem() {
        launch()
        create("안쓴것")
        delete("안쓴것")
        launch()
        XCTAssertFalse(card("안쓴것").exists)
    }

    /// 쿨타임 중인 카드는 본체를 눌러도 깨기 화면이 열리고, 쓴 기록이 있는 채로 지워도 앱이 꺼지지 않는다.
    func testCooldownCardOpensAndDeletes() {
        launch()
        create("쓴것")
        card("쓴것").tap()
        app.buttons["사용 완료"].tap()
        XCTAssertTrue(app.buttons["사용 완료"].waitForNonExistence(timeout: 5))
        card("쓴것").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars["쿨타임 깨기"].waitForExistence(timeout: 5))
        app.buttons["취소"].firstMatch.tap()
        launch()   // 저장소에서 새로 읽은 기록을 지운다
        delete("쓴것")
    }

    /// 통화가 달러로 정해진 설치에는 원화가 보이지 않는다.
    /// (통화를 지역에서 처음 정하는 것은 새로 깐 앱에서만 볼 수 있어 QALocaleTests/test_enUS 가 본다.)
    func testDollarInstallShowsNoWon() {
        launch("en-US", "en_US", ["-money.currency", "USD"])
        app.buttons["sparkles"].firstMatch.tap()
        let trip = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Overseas trip'")).firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 5))
        XCTAssertTrue(trip.label.contains("$1,500"), trip.label)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS '₩'")).count, 0)
    }
}
