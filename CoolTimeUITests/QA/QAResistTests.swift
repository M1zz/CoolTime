import XCTest

/// 2026.53.1 릴리즈노트에 약속한 것(참았어요 · 참은 횟수와 아낀 돈 · 아이템이 다 찼을 때 안내)과
/// 스토어가 말한 기록 남기기(메모 · 실제 비용 · CSV · 아이콘) (한국어 고정, 무료 상태)
final class QAResistTests: QABase {

    func has(_ label: String) -> Bool { app.staticTexts[label].waitForExistence(timeout: 5) }
    func close() { app.buttons["취소"].firstMatch.tap(); sleep(1) }
    func openStats() { app.buttons["통계 보기"].tap(); sleep(2) }

    /// 쿨타임 중에 참으면 횟수와 아낀 돈이 바로 보이고, 쿨타임은 그대로이며, 다시 켠 통계에 남는다.
    func test01_ResistDuringCooldownPersists() {
        launch()
        let name = unique("참기")
        createItem(name, chip: "1주", cost: "5000"); useItem(name)
        let before = resistTotals()
        card(name).tap(); sleep(2)
        app.buttons["참았어요"].tap()
        XCTAssertTrue(has("참은 횟수, 1"), "참은 횟수가 바로 보이지 않음")
        XCTAssertTrue(has("참아서 아낀 돈, ₩5,000"), "참아서 아낀 돈이 바로 보이지 않음")
        close()
        XCTAssertTrue(card(name).label.contains("6일"), "참았는데 쿨타임이 바뀜: \(card(name).label)")
        relaunch()
        let after = resistTotals()
        XCTAssertEqual(after.count, before.count + 1, "다시 켠 뒤 통계의 참은 횟수가 다름")
        XCTAssertEqual(after.money, before.money + 5000, "다시 켠 뒤 통계의 아낀 돈이 다름")
        XCTAssertEqual(brokenLabel(), 0, "참았는데 깬 횟수가 늘어남")
    }

    /// 사용 가능한 아이템도 참은 기록을 남길 수 있고, 아이템은 사용 가능 그대로다.
    func test02_ResistReadyItem() {
        launch()
        let name = unique("바로")
        createItem(name, cost: "7000")
        card(name).tap(); sleep(2)
        let b = app.buttons["참았어요"]
        if !b.isHittable { app.swipeUp(); sleep(1) }
        b.tap()
        XCTAssertTrue(has("참은 횟수, 1"))
        XCTAssertTrue(has("참아서 아낀 돈, ₩7,000"))
        close()
        XCTAssertTrue(card(name).label.contains("사용 가능"), "참았는데 사용 가능이 아님: \(card(name).label)")
    }

    /// 무료 5개가 찼을 때 여섯째를 더하면 방법(하나 지우기)을 알려 주고, 적던 이름은 남아 있으며, 하나 지우면 더할 수 있다.
    func test03_FullListExplainsAndDeletingFreesSlot() {
        launch()
        for i in 1...5 { createItem("칸\(i)번") }
        app.buttons["새 쿨타임 추가"].tap()
        let tf = app.textFields["이름"]
        XCTAssertTrue(tf.waitForExistence(timeout: 5))
        tf.tap(); tf.typeText("여섯째")
        app.buttons["추가"].firstMatch.tap()
        let notice = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '하나를 지우면'")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 5), "다 찼을 때 방법 안내가 없음")
        app.buttons["나중에"].tap(); sleep(2)
        XCTAssertEqual(app.textFields["이름"].value as? String, "여섯째", "안내를 닫으니 적던 이름이 사라짐")
        close()
        XCTAssertEqual(cardCount("여섯째"), 0)
        longPressAction("칸5번", "삭제")
        createItem("여섯째")
        XCTAssertEqual(cardCount("여섯째"), 1, "하나 지웠는데 새 아이템을 더할 수 없음")
    }

    /// 깰 때 남긴 메모와 실제 비용이 다시 켠 뒤 상세 기록에 있다.
    func test04_MemoAndCostInHistory() {
        launch()
        let name = unique("메모")
        createItem(name, chip: "1주", cost: "5000"); useItem(name)
        card(name).tap(); sleep(2)
        app.swipeUp(); sleep(1)
        breakWithMemo()
        relaunch()
        openStats()
        app.buttons["⭐, \(name)"].tap(); sleep(2)
        dump("history"); shot("history")
        let texts = allTexts().joined(separator: " | ")
        XCTAssertTrue(texts.contains("친구생일"), "상세 기록에 메모가 없음")
        XCTAssertTrue(texts.contains("₩3,300"), "상세 기록에 실제 비용이 없음")
    }

    /// 통계에서 CSV 내보내기를 누르면 파일을 보낼 곳을 고르는 창이 뜬다.
    func test05_ExportCSV() {
        launch()
        let name = unique("내보")
        createItem(name, chip: "1주", cost: "5000"); useItem(name)
        card(name).tap(); sleep(2)
        app.swipeUp(); sleep(1)
        breakWithMemo()
        openStats()
        app.buttons["기록 CSV 내보내기"].tap()
        XCTAssertTrue(app.cells["파일에 저장"].waitForExistence(timeout: 8), "내보내기 창이 뜨지 않음")
    }

    /// 고른 아이콘과 카테고리가 만든 아이템에 남는다.
    func test06_IconAndCategory() {
        launch()
        let name = unique("그림")
        app.buttons["새 쿨타임 추가"].tap()
        app.textFields["이름"].tap(); app.textFields["이름"].typeText(name)
        app.buttons["카테고리, 기타"].tap(); sleep(1)
        shot("category_menu")
        app.buttons.matching(NSPredicate(format: "label ENDSWITH '음식'")).firstMatch.tap(); sleep(1)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '카테고리' AND label ENDSWITH '음식'")).firstMatch.exists, "고른 카테고리가 보이지 않음")
        app.buttons["⭐"].firstMatch.tap(); sleep(2)
        dump("icon"); shot("icon")
        let icon = app.buttons["☕️"].exists ? app.buttons["☕️"] : app.buttons["☕"]
        XCTAssertTrue(icon.waitForExistence(timeout: 3), "아이콘 목록에 커피가 없음")
        icon.tap(); sleep(1)
        if !app.textFields["이름"].isHittable, app.buttons["완료"].exists { app.buttons["완료"].tap(); sleep(1) }
        app.buttons["추가"].firstMatch.tap(); sleep(2)
        relaunch()
        XCTAssertTrue(card(name).label.hasPrefix("☕"), "고른 아이콘이 남지 않음: \(card(name).label)")
    }

    /// 아이콘 목록에서 누른 그림이 그대로 골라진다(키보드 없이, 그림 넷).
    func test07_PickedIconIsTheTappedOne() {
        launch()
        var wrong: [String] = []
        for icon in ["✈️", "🍔", "🎮", "🍕"] {
            app.buttons["새 쿨타임 추가"].tap(); sleep(2)
            app.buttons["⭐"].firstMatch.tap(); sleep(2)
            let b = app.buttons[icon].firstMatch
            guard b.waitForExistence(timeout: 3) else { wrong.append("\(icon): 목록에 없음"); close(); continue }
            b.tap(); sleep(2)
            shot("icon_after_\(icon)")
            // 맨 위 미리보기 그림(이름 · 주기 글 위)
            let preview = app.staticTexts.allElementsBoundByIndex.first {
                $0.frame.minY > 150 && $0.frame.maxY < 275 && abs($0.frame.midX - app.frame.midX) < 30 && $0.label != "이름"
            }?.label ?? "없음"
            print("QAICON tapped=\(icon) preview=\(preview)")
            if preview != icon { wrong.append("\(icon) 을 눌렀는데 \(preview)") }
            close()
        }
        XCTAssertTrue(wrong.isEmpty, "누른 아이콘과 골라진 아이콘이 다름: \(wrong)")
    }

    // MARK: 도우미

    /// 깨기 화면에 메모 '친구생일' 과 실제 비용 3300 을 적고 깬다.
    func breakWithMemo() {
        let memo = app.textFields["왜 사용하나요?"], cost = app.textFields["0"]
        memo.tap(); memo.typeText("친구생일")
        cost.tap(); cost.typeText("3300")
        let confirm = app.buttons["쿨타임 깨고 사용하기"]
        if !confirm.isHittable { app.swipeUp(); sleep(1) }
        shot("memo_filled")
        for typed in ["친구생일", "3300"] {   // 적으면 자리표시글이 사라져 값으로 찾는다
            XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", typed)).firstMatch.exists, "\(typed) 가 적히지 않음")
        }
        confirm.tap(); sleep(2)
    }

    func resistTotals() -> (count: Int, money: Int) {
        openStats(); defer { app.buttons["완료"].firstMatch.tap(); sleep(1) }
        func num(_ prefix: String) -> Int {
            let e = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
            return e.exists ? Int(e.label.split(separator: ",", maxSplits: 1).last!.filter(\.isNumber)) ?? -1 : 0
        }
        return (num("참은 횟수,"), num("참아서 아낀 돈,"))
    }

    func brokenLabel() -> Int {
        openStats(); defer { app.buttons["완료"].firstMatch.tap(); sleep(1) }
        let l = app.staticTexts["깬 횟수"]
        return Int(app.staticTexts.allElementsBoundByIndex.last {
            Int($0.label) != nil && abs($0.frame.midX - l.frame.midX) < 40 && $0.frame.maxY <= l.frame.minY + 2
        }?.label ?? "-1") ?? -1
    }
}
