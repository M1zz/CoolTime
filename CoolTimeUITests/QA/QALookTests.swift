import XCTest

/// 눈으로 보이는 것: 화면 바탕 · 글자 대비 · 하위 화면 번역 (ko · en-US)
final class QALookTests: QABase {

    /// 아이템이 없는 첫 화면의 바탕색이 화면 끝까지 깔린다.
    func test_EmptyHomeBackgroundFillsScreen() {
        launch()
        XCTAssertEqual(allCards().count, 0)
        shot("home_empty_bg")
        let p = pixels(app.screenshot().image)
        let y = p.h * 2 / 3, mid = p.at(p.w / 2, y), left = p.at(p.w / 50, y), right = p.at(p.w * 49 / 50, y)
        for (side, c) in [("왼쪽", left), ("오른쪽", right)] {
            XCTAssertLessThan(abs(c.r - mid.r) + abs(c.g - mid.g) + abs(c.b - mid.b), 6,
                              "\(side) 끝 바탕색 \(c) 이 가운데 \(mid) 와 다름 — 바탕이 화면 끝까지 깔리지 않음")
        }
    }

    /// 긴 이름의 카드: 이름이 끝까지 보이는지 사진으로 남긴다(줄바꿈 모양은 사람이 본다).
    func test_LongNameCard() {
        launch()
        for n in ["야식배달떡볶이", "리셋42210", "주말 카페 디저트"] { createItem(n, cost: "5000") }
        shot("long_names")
        for n in ["야식배달떡볶이", "리셋42210", "주말 카페 디저트"] {
            XCTAssertTrue(app.staticTexts[n].exists, "\(n) 이 카드에 없음")
        }
    }

    /// 읽어야 하는 글자의 명도 대비가 적어도 3:1 이다(WCAG 큰 글자 기준 — 본문 기준 4.5:1 보다 너그럽다).
    func test_TextContrast() {
        launch()
        var low: [String] = []
        func see(_ what: String, _ e: XCUIElement) {
            guard e.waitForExistence(timeout: 5) else { low.append("\(what): 못 찾음"); return }
            let c = contrast(e); print("QACON \(what) \(String(format: "%.2f", c))")
            if c < 3 { low.append("\(what) \(String(format: "%.2f", c)):1") }
        }
        app.buttons["템플릿에서 추가"].tap(); sleep(2)
        see("템플릿 이름 '해외여행'", app.staticTexts["해외여행"]); see("템플릿 값", app.staticTexts["₩1,500,000"].firstMatch)
        shot("contrast_templates")
        app.buttons["완료"].firstMatch.tap(); sleep(1)
        app.buttons["새 쿨타임 추가"].tap(); sleep(2)
        see("주기 단추 '1주'", app.buttons["1주"])
        app.buttons["취소"].firstMatch.tap(); sleep(1)
        XCTAssertTrue(low.isEmpty, "흐려서 읽기 어려운 글자: \(low)")
    }

    /// 설정의 하위 화면 · 참았어요 · 다 찼을 때 안내를 그 언어로 돌며 번역 안 된 글을 잡는다.
    func subscreens(_ l: String, rows: [String]) {
        launch(l)
        var bad: [String] = []
        func see(_ s: String) {
            let b = Set(untranslated(allTexts())).subtracting(["한국어"]); shot("\(l)_sub_\(s)")
            print("QASUB \(l) \(s) bad=\(b.sorted())"); bad += b.map { "\(s): \($0)" }
        }
        app.buttons["plus.circle.fill"].tap(); sleep(2)
        let nameField = app.textFields[l == "ko" ? "이름" : "Name"]
        nameField.tap(); nameField.typeText("Latte")
        app.buttons.allElementsBoundByIndex.last { $0.isHittable && $0.frame.minY < 130 && $0.frame.minX > 300 }?.tap(); sleep(2)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Latte'")).firstMatch.tap(); sleep(2)
        app.swipeUp(); sleep(1)
        app.buttons[l == "ko" ? "참았어요" : "I Held Off"].tap(); sleep(2); see("resist")
        app.terminate(); launch(l)
        app.buttons["chart.bar.fill"].tap(); sleep(2); see("stats_resist")
        app.buttons["⭐, Latte"].tap(); sleep(2); see("history")
        for (i, row) in rows.enumerated() {
            app.terminate(); launch(l)
            app.buttons["gearshape.fill"].tap(); sleep(1)
            let b = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", row)).firstMatch
            if !b.waitForExistence(timeout: 3) { app.swipeUp(); sleep(1) }   // 화면 아래 행은 밀어야 생긴다
            guard b.waitForExistence(timeout: 5) else { bad.append("\(row): 설정에 없음"); continue }
            b.tap(); sleep(3); see("row\(i)")
        }
        XCTAssertTrue(bad.isEmpty, "번역 문제: \(bad)")
    }

    func test_sub_ko() {
        subscreens("ko", rows: ["개발자 응원하기", "선물하기", "피드백 보내기", "Siri와 단축어", "함께 쓰는 앱", "내 데이터는 어디에", "백업 및 복원", "앞으로 만들 기능"])
    }

    func test_sub_enUS() {
        subscreens("en-US", rows: ["Support the Developer", "Send a Gift", "Send Feedback", "Siri & Shortcuts", "Apps that work together", "Where My Data Lives", "Backup & Restore", "Coming Features"])
    }
}
