import XCTest

/// 스토어에 약속한 핵심 기능 + 다시 켠 뒤 저장 유지 (한국어 고정)
final class QACoreTests: QABase {

    /// 쿨타임 걸기: 직접 만든 아이템이 '사용 가능'에 나타나고, 다시 켜도 남는다.
    func test01_CreateCustomItemPersists() {
        launch()
        let name = unique("직접")
        createItem(name, chip: "1주", cost: "12000")
        let c = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
        XCTAssertTrue(c.waitForExistence(timeout: 5), "만든 아이템이 첫 화면에 없음")
        XCTAssertTrue(c.label.contains("사용 가능"), "새 아이템이 사용 가능 상태가 아님: \(c.label)")
        relaunch()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch.waitForExistence(timeout: 5),
                      "다시 켠 뒤 만든 아이템이 사라짐")
    }

    /// 이름 없이는 추가할 수 없다.
    func test02_AddDisabledWithoutName() {
        launch()
        app.buttons["새 쿨타임 추가"].tap()
        XCTAssertTrue(app.textFields["이름"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["추가"].firstMatch.isEnabled, "이름이 비었는데 추가 버튼이 눌린다")
        app.buttons["취소"].firstMatch.tap()
    }

    /// 사용하면 쿨타임이 시작되고(남은 시간 표시), 다시 켜도 쿨타임 중이다.
    func test03_UseStartsCooldownAndPersists() {
        launch()
        let name = unique("사용")
        createItem(name, chip: "1주")
        useItem(name)
        let c = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
        XCTAssertTrue(c.waitForExistence(timeout: 5))
        XCTAssertTrue(c.label.contains("남음"), "사용 뒤 남은 시간이 보이지 않음: \(c.label)")
        XCTAssertTrue(c.label.contains("6일"), "1주 쿨타임인데 남은 시간이 6일대가 아님: \(c.label)")
        relaunch()
        let c2 = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
        XCTAssertTrue(c2.waitForExistence(timeout: 5), "다시 켠 뒤 아이템이 사라짐")
        XCTAssertTrue(c2.label.contains("남음"), "다시 켠 뒤 쿨타임이 풀림: \(c2.label)")
    }

    /// 쿨타임을 깨기 전에 경고(남은 시간, 준수율 하락)를 보여 주고, 깨면 기록이 남는다.
    func test04_BreakCooldownWarnsAndRecords() {
        launch()
        let name = unique("깨기")
        createItem(name, chip: "1주", cost: "5000")
        useItem(name)
        // 통계의 깬 횟수(전)
        let brokeBefore = brokenCount()
        let c = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
        let breakBtn = c.buttons["깨기"].exists ? c.buttons["깨기"] :
            app.buttons.matching(NSPredicate(format: "label == '깨기'")).element(boundBy: indexOfBreak(for: name))
        breakBtn.tap(); sleep(2)
        dump("break_sheet")
        shot("break_sheet_ko")
        let texts = allTexts().joined(separator: " | ")
        XCTAssertTrue(texts.contains("준수율"), "깨기 전에 준수율 하락 안내가 없음: \(texts)")
        XCTAssertTrue(texts.contains("남") || texts.contains("시간"), "깨기 전에 남은 시간 안내가 없음")
        // 메모 · 실제 비용 입력
        let fields = app.textFields.allElementsBoundByIndex.filter { $0.isHittable && $0.placeholderValue != "아이템 검색..." }
        XCTAssertFalse(fields.isEmpty, "메모 · 실제 비용을 남길 칸이 없음")
        fields.first?.tap(); fields.first?.typeText("QA 메모")
        // 확정 버튼: 시트 안의 '깨기'/'사용' 이 들어간 마지막 버튼
        let confirm = app.buttons["쿨타임 깨고 사용하기"]
        XCTAssertTrue(confirm.exists, "깨기 확정 버튼이 없음")
        if !confirm.isHittable { app.buttons["시트 손잡이"].firstMatch.swipeUp(); sleep(1) }
        if !confirm.isHittable { app.swipeUp(); sleep(1) }
        shot("break_sheet_full_ko")
        confirm.tap(); sleep(2)
        dump("after_break")
        XCTAssertEqual(brokenCount(), brokeBefore + 1, "쿨타임을 깼는데 통계의 깬 횟수가 늘지 않음")
        relaunch()
        XCTAssertEqual(brokenCount(), brokeBefore + 1, "다시 켠 뒤 깬 기록이 사라짐")
    }

    /// 지운 아이템은 다시 켜도 없다.
    func test05_DeletePersists() {
        launch()
        let name = unique("삭제")
        createItem(name)
        useItem(name)   // 길게 눌러 메뉴가 나오는 것은 쿨타임 중 카드뿐이다
        longPressAction(name, "삭제")
        XCTAssertEqual(app.state, .runningForeground, "삭제하자 앱이 꺼짐")
        // 확인 창이 있으면 확정
        let confirm = app.buttons.matching(NSPredicate(format: "label == '삭제'")).firstMatch
        if confirm.waitForExistence(timeout: 2) { confirm.tap(); sleep(1) }
        XCTAssertEqual(cardCount(name), 0, "삭제했는데 아직 보임")
        relaunch()
        XCTAssertEqual(cardCount(name), 0, "다시 켠 뒤 지운 아이템이 되살아남")
    }

    /// 쿨타임 리셋: 쿨타임 중인 아이템이 바로 사용 가능으로 돌아오고 다시 켜도 유지된다.
    func test06_ResetCooldownPersists() {
        launch()
        let name = unique("리셋")
        createItem(name)
        useItem(name)
        longPressAction(name, "쿨타임 리셋")
        let c = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
        XCTAssertTrue(c.waitForExistence(timeout: 5))
        XCTAssertTrue(c.label.contains("사용 가능"), "리셋했는데 사용 가능이 아님: \(c.label)")
        relaunch()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch.label.contains("사용 가능"),
                      "다시 켠 뒤 리셋이 풀림")
    }

    /// 추천 템플릿: 한 번 눌러 추가되고 다시 켜도 남는다.
    func test07_TemplateAddPersists() throws {
        launch()
        relaunch(); sleep(3)   // iCloud 자동 복원이 들어온 뒤에 센다(복원은 첫·둘째 실행 중에 들어온다)
        let before = cardCount("호캉스")
        if allCards().count >= 5 { throw XCTSkip("자동 복원된 아이템이 무료 한도(5개)를 채워 템플릿을 더할 수 없는 상태") }
        app.buttons["템플릿에서 추가"].tap()
        let t = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '🏨, 호캉스'")).firstMatch
        XCTAssertTrue(t.waitForExistence(timeout: 5), "템플릿 목록에 호캉스가 없음")
        t.tap(); sleep(2)
        dump("after_template_tap")
        if app.buttons["완료"].exists { app.buttons["완료"].tap(); sleep(1) }
        XCTAssertEqual(cardCount("호캉스"), before + 1, "템플릿을 눌렀는데 첫 화면에 추가되지 않음")
        relaunch()
        XCTAssertEqual(cardCount("호캉스"), before + 1, "다시 켠 뒤 템플릿 아이템이 사라짐")
    }

    /// 검색: 이름으로 걸러진다.
    func test08_SearchFilters() {
        launch()
        let a = unique("검색가")
        createItem(a)
        let search = app.textFields["아이템 검색..."]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText(a)
        sleep(1)
        XCTAssertGreaterThanOrEqual(cardCount(a), 1, "검색어와 같은 아이템이 안 보임")
        XCTAssertEqual(cardCount("호캉스"), 0, "검색어와 다른 아이템이 남아 있음")
    }

    /// 온보딩을 끝내면 다시 켜도 다시 나오지 않는다(설정 저장).
    func test09_OnboardingStaysDone() {
        launch()
        relaunch()
        XCTAssertFalse(app.buttons["건너뛰기"].exists || app.buttons["다음"].exists, "온보딩을 끝냈는데 다시 나옴")
        XCTAssertTrue(app.buttons["새 쿨타임 추가"].exists)
    }

    /// 사용 가능한(아직 안 쓴) 아이템도 지울 수 있어야 한다.
    func test10_DeleteAvailableItem() {
        launch()
        let name = unique("미사용")
        createItem(name)
        let c = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
        c.press(forDuration: 1.5); sleep(1)
        var found = app.buttons["삭제"].exists
        if !found {
            dump("available_longpress"); shot("available_longpress")
            if app.buttons["취소"].exists { app.buttons["취소"].firstMatch.tap(); sleep(1) }
            c.swipeLeft(); sleep(1)
            found = app.buttons["삭제"].exists
        }
        XCTAssertTrue(found, "아직 안 쓴 아이템을 지울 길이 없음(길게 누르면 사용하기 화면이 열림, 밀기도 반응 없음)")
        app.buttons["삭제"].tap(); sleep(1)
        XCTAssertEqual(cardCount(name), 0, "안 쓴 아이템을 지웠는데 아직 보임")
        relaunch()
        XCTAssertEqual(cardCount(name), 0, "다시 켠 뒤 지운 아이템이 되살아남")
    }

    /// 쓴 기록이 있는 아이템을 지워도 앱이 꺼지지 않는다(3번 되풀이).
    /// 무료 한도(5개) 때문에 새로 만들지 않고, 이미 있는 아이템을 써서 기록을 만든 뒤 지운다.
    func test11_DeleteUsedItemsNoCrash() {
        launch()
        if allCards().count < 3 { relaunch(); sleep(3) }   // 새로 깐 첫 실행이면 기존 기록이 다시 켤 때 나타난다
        while allCards().count < 3 { createItem(unique("기록"), cost: "5000"); sleep(1) }
        for i in 0..<3 {
            let available = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', 사용 가능'")).allElementsBoundByIndex
            guard let target = available.first else { break }
            let label = target.label
            let name = String(label.split(separator: ",")[0].split(separator: " ", maxSplits: 1).last ?? "")
            target.tap()
            XCTAssertTrue(app.buttons["사용 완료"].waitForExistence(timeout: 5))
            app.buttons["사용 완료"].tap(); sleep(2)
            longPressAction(name, "삭제")
            sleep(2)
            if app.state != .runningForeground { shot("crash_after_delete") }
            XCTAssertEqual(app.state, .runningForeground, "쓴 기록이 있는 아이템(\(name))을 지우자 앱이 꺼짐(\(i + 1)번째)")
            XCTAssertEqual(cardCount(name), 0, "\(name) 이 지워지지 않음")
        }
    }

    /// 앱을 지우고 새로 깔면 빈 상태로 시작하고, 껐다 켜도 지운 예전 기록이 돌아오지 않는다.
    /// 실행 전에 앱을 지워야 의미가 있다. iCloud 에 로그인하지 않은 시뮬레이터에서는 iCloud 자동 복원까지는 가리지 못한다.
    func test12_ReinstallStaysEmptyAfterRelaunch() {
        cleansFirstLaunch = false
        launch()
        let first = allCards().count
        print("QAORIGIN first=\(first)")
        relaunch()
        sleep(3)
        let second = allCards().count
        print("QAORIGIN second=\(second)")
        if second != first { shot("reinstall_old_items_back") }
        XCTAssertEqual(second, first, "새로 깐 첫 실행엔 \(first)개였는데 껐다 켜니 \(second)개 — 지운 앱의 예전 아이템이 돌아옴")
    }

    // MARK: 도우미

    func indexOfBreak(for name: String) -> Int {
        let cards = app.buttons.matching(NSPredicate(format: "label CONTAINS '남음'")).allElementsBoundByIndex
        let target = cards.firstIndex { $0.label.contains(" \(name),") } ?? 0
        return target
    }

    /// 통계 화면의 '깬 횟수' 숫자
    func brokenCount() -> Int {
        app.buttons["통계 보기"].tap()
        let label = app.staticTexts["깬 횟수"]
        XCTAssertTrue(label.waitForExistence(timeout: 5), "통계 화면이 뜨지 않음")
        // '깬 횟수' 바로 위 숫자
        let nums = app.staticTexts.allElementsBoundByIndex.filter {
            Int($0.label) != nil && abs($0.frame.midX - label.frame.midX) < 40 && $0.frame.maxY <= label.frame.minY + 2
        }
        let value = Int(nums.last?.label ?? "-1") ?? -1
        app.buttons["완료"].tap(); sleep(1)
        return value
    }
}
