import XCTest

/// 버튼: 누르면 무언가 일어나고, 되돌아올 길이 있는가(한국어 고정).
/// 결제 확정 · 바깥 링크(리뷰, 개인정보, 지원, 퇴사각) · 개발자 응원(결제)은 누르지 않는다.
final class QAButtonTests: QABase {

    func fingerprint() -> String { allTexts().joined(separator: "|") }

    func openSettings() {
        app.buttons["설정"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["설정"].waitForExistence(timeout: 5), "설정 화면이 뜨지 않음")
    }

    /// 설정의 화면 이동 버튼들: 눌러서 새 화면이 뜨고, 돌아갈 버튼이 있다. 행마다 앱을 새로 켠다.
    func test_SettingsRows() {
        var dead: [String] = []
        for row in ["쿨타임 Plus · Pro", "개발자 응원하기", "선물하기", "함께 쓰는 앱", "내 데이터는 어디에", "Siri와 단축어", "백업 및 복원", "앞으로 만들 기능", "피드백 보내기", "친구에게 소개하기"] {
            if app != nil { app.terminate() }
            launch()
            app.buttons["gearshape.fill"].tap()
            let b = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", row)).firstMatch
            if !b.waitForExistence(timeout: 3) { app.swipeUp(); sleep(1) }   // 화면 아래 행은 밀어야 생긴다
            guard b.waitForExistence(timeout: 5) else { dead.append("\(row): 버튼 없음"); continue }
            sleep(1)
            let before = allTexts()
            b.tap(); sleep(3)
            let after = allTexts()
            let changed = Set(after) != Set(before) || app.otherElements["ActivityListView"].exists
            print("QABTN \(row) changed=\(changed) new=\(Array(Set(after).subtracting(before)).prefix(8))")
            if !changed { dead.append("\(row): 눌러도 반응 없음"); shot("dead_\(row)") }
            // 돌아갈 길: 뒤로(시트 안 내비게이션의 '설정') · 닫기류 버튼
            let back = app.buttons.allElementsBoundByIndex.first { e in
                e.isHittable && ["설정", "나중에", "닫기", "완료", "취소", "Close", "Cancel"].contains(e.label) && e.identifier != "gearshape.fill" && e.frame.minY < 140
            }
            print("QABTN \(row) back=\(back?.label ?? "없음")")
            let systemShare = app.otherElements["ActivityListView"].exists || app.buttons["Save as Shortcut"].exists
            if systemShare { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap(); sleep(2); continue } // 시스템 공유 시트: 바깥을 눌러 닫는다
            if changed && back == nil { dead.append("\(row): 돌아갈 버튼 없음"); shot("stuck_\(row)") }
            if let back { back.tap(); sleep(2) }
        }
        XCTAssertTrue(dead.isEmpty, "\(dead)")
    }

    /// 통계의 잠긴 칸을 누르면 구독 안내가 뜨고 닫을 수 있다.
    func test_StatsLockedOpensPaywall() {
        launch()
        app.buttons["통계 보기"].tap()
        let locked = app.buttons["Pro에서 열려요"].firstMatch
        XCTAssertTrue(locked.waitForExistence(timeout: 5))
        locked.tap(); sleep(2)
        let paywall = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '구독' OR label == 'Pro'")).count > 0
        XCTAssertTrue(paywall, "잠긴 칸을 눌러도 구독 안내가 안 뜸")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        sleep(2)
        XCTAssertTrue(app.staticTexts["통계"].exists || app.buttons["새 쿨타임 추가"].isHittable, "구독 안내를 닫을 수 없음")
    }

    /// 쿨타임 중인 카드 본체를 누르면 무언가(상세 · 깨기 안내) 반응한다.
    func test_CooldownCardTapResponds() {
        launch()
        let name = unique("카드")
        let before = allCards().count
        if before >= 5 { // 무료 한도: 있는 아이템으로
            let a = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', 사용 가능'")).firstMatch
            a.tap(); app.buttons["사용 완료"].tap(); sleep(2)
        } else {
            createItem(name); useItem(name)
        }
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS '남음'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let fp = fingerprint()
        // '깨기' 버튼이 아닌 카드 왼쪽(이름 자리)을 누른다
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap(); sleep(2)
        let responded = fingerprint() != fp
        if !responded { shot("cooldown_card_tap_noop") }
        XCTAssertTrue(responded, "쿨타임 중인 카드를 눌러도 아무 반응이 없음('깨기' 버튼만 동작)")
    }
}
