import XCTest

/// 다국어: 언어마다 주요 화면을 돌며 번역 안 된 글 · 키 노출을 모으고 화면을 남긴다.
/// 문구가 아니라 아이콘 식별자 · 자리로 찾는다. 새로 깐 상태에서 돌려야 온보딩까지 본다.
final class QALocaleTests: QABase {
    var problems: [String] = []
    var userNames: Set<String> = []   // 사용자가 지은 아이템 이름(번역 대상 아님)

    func check(_ screen: String) {
        sleep(1)
        let texts = allTexts()
        // 카드 라벨 "⭐ 이름, 상태" · 통계 라벨 "⭐, 이름" 에서 이름을 모은다
        for t in texts {
            if let m = t.range(of: "^\\S+ ([^,]+), ", options: .regularExpression) {
                userNames.insert(String(t[m].dropFirst(t[m].split(separator: " ")[0].count + 1).dropLast(2)))
            }
            if let m = t.range(of: "^\\S+, (.+)$", options: .regularExpression) {
                userNames.insert(String(t[m].split(separator: ",", maxSplits: 1)[1].dropFirst()))
            }
        }
        if lang != "ko" && screen.hasPrefix("templates") {
            for t in Set(texts) where t.contains("₩") { problems.append("[\(lang)] \(screen): 원화 표시 \(t)") }
        }
        let keyboard: Set<String> = ["한국어"]   // 키보드 이름(시스템)
        let bad = untranslated(texts).filter { t in !keyboard.contains(t) && !userNames.contains { !$0.isEmpty && t.contains($0) } }
        for b in Set(bad) { problems.append("[\(lang)] \(screen): \(b)") }
        shot("\(lang)_\(screen)")
        print("QALOC \(lang) \(screen) texts=\(texts.count) bad=\(Set(bad).sorted())")
    }

    func closeSheet() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.13))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        sleep(1)
    }

    /// 화면 아래쪽의 가장 넓은 버튼(온보딩 다음 · 시작)
    func bottomWideButton() -> XCUIElement? {
        app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.width > 300 && $0.frame.minY > 700 }
            .max { $0.frame.minY < $1.frame.minY }
    }

    func runLocale(_ l: String, itemName: String) {
        lang = l
        app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(l))", "-AppleLocale", l == "ko" ? "ko_KR" : "en_US"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        sleep(2)
        // 온보딩
        var page = 0
        while app.buttons["plus.circle.fill"].isHittable == false, let b = bottomWideButton(), page < 6 {
            check("onboarding\(page)"); b.tap(); sleep(1); page += 1
        }
        XCTAssertTrue(app.buttons["plus.circle.fill"].waitForExistence(timeout: 5), "[\(l)] 첫 화면에 닿지 못함")
        check("home_empty")
        // 새 쿨타임
        app.buttons["plus.circle.fill"].tap(); sleep(2)
        check("add")
        let tf = app.textFields.firstMatch; tf.tap(); tf.typeText(itemName)
        app.swipeUp(); sleep(1); check("add_bottom")
        // 오른쪽 위 확정 버튼
        let confirm = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.minY < 130 && $0.frame.minX > 300 && $0.isEnabled }.last
        XCTAssertNotNil(confirm, "[\(l)] 추가 버튼 없음"); confirm?.tap(); sleep(2)
        check("home_item")
        // 사용하기 → 쿨타임 → 깨기
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", itemName)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "[\(l)] 만든 아이템이 없음")
        card.tap(); sleep(2); check("use_sheet")
        let useBtn = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.width > 300 }.max { $0.frame.minY < $1.frame.minY }
        useBtn?.tap(); sleep(2)
        check("home_cooldown")
        let breakBtn = card.buttons.firstMatch
        if breakBtn.exists { breakBtn.tap(); sleep(2); check("break_sheet"); app.swipeUp(); sleep(1); check("break_sheet_bottom"); closeSheet() }
        // 템플릿
        app.buttons["sparkles"].firstMatch.tap(); sleep(2); check("templates")
        app.swipeUp(); app.swipeUp(); sleep(1); check("templates_bottom")
        closeSheet()
        // 통계
        app.buttons["chart.bar.fill"].tap(); sleep(2); check("stats")
        app.swipeUp(); sleep(1); check("stats_bottom")
        closeSheet()
        // 설정과 하위 화면
        app.buttons["gearshape.fill"].tap(); sleep(2); check("settings")
        app.swipeUp(); sleep(1); check("settings_bottom"); app.swipeDown(); sleep(1)
        let plus = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Plus · Pro'")).firstMatch
        if plus.exists { plus.tap(); sleep(3); check("settings_paywall"); app.swipeUp(); sleep(1); check("settings_paywall_bottom") }
    }

    func test_ko() {
        runLocale("ko", itemName: "커피QA")
        XCTAssertTrue(problems.isEmpty, "번역 문제: \(problems)")
    }

    func test_enUS() {
        runLocale("en-US", itemName: "Coffee QA")
        XCTAssertTrue(problems.isEmpty, "번역 문제: \(problems)")
    }
}
