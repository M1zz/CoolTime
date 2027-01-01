import XCTest

/// QA 공통: 언어 고정 실행, 온보딩 넘기기, 화면 기록, 아이템 만들기.
class QABase: XCTestCase {
    var app: XCUIApplication!
    var lang = "ko"
    /// 격리: 시험의 첫 실행에서 앞 시험이 남긴 아이템을 지운다(무료 5개 한도에 걸리지 않게).
    var cleansFirstLaunch = true

    override func setUp() {
        continueAfterFailure = false
    }

    func launch(_ lang: String = "ko") {
        self.lang = lang
        app = XCUIApplication()
        let locale = lang == "ko" ? "ko_KR" : "en_US"
        app.launchArguments += ["-AppleLanguages", "(\(lang))", "-AppleLocale", locale]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        sleep(1)
        let skip = app.buttons[lang == "ko" ? "건너뛰기" : "Skip"]
        if skip.waitForExistence(timeout: 2) { skip.tap(); sleep(1) }
        if cleansFirstLaunch { cleansFirstLaunch = false; clearAll() }
    }

    /// 첫 화면의 아이템 카드 전부(사용 가능 · 쿨타임 중)
    func allCards() -> [XCUIElement] {
        app.buttons.matching(NSPredicate(format: "label MATCHES[c] %@", ".+, (사용 가능|쿨타임 .*|Available|Ready|.*left|.*remaining)$")).allElementsBoundByIndex
    }

    /// 격리: 남아 있는 아이템을 길게 눌러 모두 지운다(무료는 5개까지라 매번 비운다).
    func clearAll() {
        for _ in 0..<10 {
            guard let c = allCards().first else { return }
            c.press(forDuration: 1.5)
            let del = app.buttons["trash"]   // 메뉴의 삭제(언어와 무관한 식별자)
            if !del.waitForExistence(timeout: 3) {
                dump("clear_no_menu"); shot("clear_no_menu")
                XCTFail("길게 눌렀는데 삭제 메뉴가 없음: \(c.label)"); return
            }
            del.tap(); sleep(1)
            if app.alerts.count > 0 || app.sheets.count > 0 {
                let confirm = app.buttons.matching(NSPredicate(format: "label == '삭제'")).firstMatch
                if confirm.exists { confirm.tap(); sleep(1) }
            }
        }
    }

    /// 강제로 끄고 다시 켠다.
    func relaunch() {
        app.terminate()
        launch(lang)
    }

    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func dump(_ tag: String) {
        print("=====QADUMP \(tag) BEGIN=====")
        print(app.debugDescription)
        print("=====QADUMP \(tag) END=====")
    }

    func unique(_ prefix: String) -> String {
        "\(prefix)\(Int(Date().timeIntervalSince1970) % 100000)"
    }

    func card(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@ OR label CONTAINS %@", name, " \(name),")).firstMatch
    }

    func cardCount(_ name: String) -> Int {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).count
    }

    /// 새 쿨타임을 직접 만든다(한국어 화면 기준).
    func createItem(_ name: String, chip: String = "1주", cost: String? = nil) {
        app.buttons["새 쿨타임 추가"].tap()
        let tf = app.textFields["이름"]
        XCTAssertTrue(tf.waitForExistence(timeout: 5), "새 쿨타임 화면이 뜨지 않음")
        tf.tap(); tf.typeText(name)
        app.swipeUp(); sleep(1)
        let chipButton = app.buttons[chip].firstMatch
        if chipButton.exists { chipButton.tap() }
        if let cost {
            let costField = app.textFields["0"]
            if costField.exists { costField.tap(); costField.typeText(cost) }
        }
        app.buttons["추가"].firstMatch.tap()
        XCTAssertTrue(app.buttons["새 쿨타임 추가"].waitForExistence(timeout: 5), "추가 뒤 첫 화면으로 돌아오지 않음")
        sleep(1)
    }

    /// 사용 가능한 아이템을 사용한다.
    func useItem(_ name: String) {
        let c = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
        XCTAssertTrue(c.waitForExistence(timeout: 5), "\(name) 카드가 없음")
        c.tap()
        let done = app.buttons["사용 완료"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "사용하기 화면이 뜨지 않음")
        done.tap(); sleep(2)
    }

    func longPressAction(_ name: String, _ action: String) {
        let c = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " \(name),")).firstMatch
        XCTAssertTrue(c.waitForExistence(timeout: 5))
        c.press(forDuration: 1.5)
        let b = app.buttons[action]
        XCTAssertTrue(b.waitForExistence(timeout: 5), "길게 누른 메뉴에 \(action) 없음")
        b.tap(); sleep(1)
    }

    /// 화면의 모든 글(라벨 · 값 · 안내문) — 스냅숏 한 번으로 읽는다
    func allTexts() -> [String] {
        guard let root = try? app.snapshot() else { return [] }
        var out: [String] = []
        func walk(_ e: XCUIElementSnapshot) {
            out.append(e.label)
            if let v = e.value as? String { out.append(v) }
            if let p = e.placeholderValue { out.append(p) }
            e.children.forEach(walk)
        }
        walk(root)
        return out.filter { !$0.isEmpty }
    }

    /// 다국어 점검: 한글이 섞였는지, 키 이름이 그대로 보이는지
    func untranslated(_ texts: [String]) -> [String] {
        texts.filter { t in
            let hangul = lang != "ko" && t.range(of: "\\p{Script=Hangul}", options: .regularExpression) != nil
            let rawKey = t.range(of: "^[a-z][a-zA-Z0-9]*([._][a-zA-Z0-9]+)+$", options: .regularExpression) != nil
            return hangul || rawKey
        }
    }

    // MARK: 화면 점(픽셀)으로 보는 것

    typealias RGB = (r: Double, g: Double, b: Double)

    /// 그림의 점 색 전부(가로 200점 이하로 줄이지 않고 그대로 읽는다)
    func pixels(_ image: UIImage) -> (w: Int, h: Int, at: (Int, Int) -> RGB) {
        let cg = image.cgImage!, w = cg.width, h = cg.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (w, h, { x, y in let i = (y * w + x) * 4; return (Double(data[i]), Double(data[i + 1]), Double(data[i + 2])) })
    }

    /// 글자와 바탕의 명도 대비(WCAG). 바탕은 가장 많은 색, 글자는 바탕과 가장 먼 색으로 본다.
    func contrast(_ element: XCUIElement) -> Double {
        let p = pixels(element.screenshot().image)
        func lum(_ c: RGB) -> Double {
            func f(_ v: Double) -> Double { let s = v / 255; return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
            return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
        }
        var count: [Int: (Int, Double)] = [:]
        for y in 0..<p.h { for x in 0..<p.w {
            let c = p.at(x, y), key = Int(c.r) << 16 | Int(c.g) << 8 | Int(c.b)
            count[key] = ((count[key]?.0 ?? 0) + 1, count[key]?.1 ?? lum(c))
        } }
        guard let bg = count.values.max(by: { $0.0 < $1.0 })?.1 else { return 0 }
        return count.values.filter { $0.0 >= 5 }.map { (max($0.1, bg) + 0.05) / (min($0.1, bg) + 0.05) }.max() ?? 0
    }
}
