//
//  TogetherUITests.swift
//  TogetherUITests
//
//  Created by 廖云丰 on 2026/3/9.
//

import XCTest

final class TogetherUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testAddOpensCorrectEditorAndCancelPreservesTab() {
        let app = XCUIApplication()
        app.launch()

        let bar = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        XCTAssertEqual(bar.buttons.count, 3)
        for (name, heading) in [("待办", "新建待办"), ("定期", "新建定期任务"), ("截图", "新建待办")] {
            let tab = bar.buttons[name]
            XCTAssertTrue(tab.waitForExistence(timeout: 10))
            tab.tap()
            XCTAssertTrue(tab.wait(for: \.isSelected, toEqual: true, timeout: 3))
            let pageTitle = app.navigationBars.staticTexts["together.home.title"]
            XCTAssertTrue(pageTitle.wait(for: \.label, toEqual: name, timeout: 3))
            XCTAssertEqual(pageTitle.frame.midX, app.frame.midX, accuracy: 3)
            let add = app.buttons["together.bottom-toolbar.add"]
            XCTAssertTrue(add.wait(for: \.isHittable, toEqual: true, timeout: 3))
            for item in bar.buttons.allElementsBoundByIndex {
                XCTAssertEqual(item.frame.midY, add.frame.midY, accuracy: 3)
                XCTAssertGreaterThanOrEqual(item.frame.width, 44)
                XCTAssertEqual(item.frame.height, 62, accuracy: 1)
                XCTAssertLessThan(item.frame.maxX, add.frame.minX)
            }
            XCTAssertGreaterThanOrEqual(add.frame.width, 44)
            XCTAssertLessThanOrEqual(add.frame.maxX, app.frame.maxX)
            if app.frame.height > app.frame.width {
                let right = app.frame.maxX - add.frame.maxX
                let bottom = app.frame.maxY - add.frame.maxY
                XCTAssertEqual(right, bottom, accuracy: 2)
                XCTAssertGreaterThanOrEqual(bottom, 19)
            }
            add.tap()

            let title = app.descendants(matching: .any)["together.task-creation.title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertTrue(app.navigationBars[heading].exists)
            app.navigationBars.buttons["取消"].tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(tab.isSelected)
        }
    }

    @MainActor
    func testSettingsOpensFromLeadingButtonAndPreservesTab() {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        let settings = app.navigationBars.buttons["together.home.settings"]
        let title = app.navigationBars.staticTexts["together.home.title"]
        let subtitle = app.navigationBars.staticTexts["together.home.subtitle"]
        for name in ["待办", "定期", "截图", "定期"] {
            let tab = tabs.buttons[name]
            tab.tap()
            XCTAssertTrue(title.wait(for: \.label, toEqual: name, timeout: 3))
            XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 3))
            XCTAssertEqual(settings.label, "设置")
            XCTAssertLessThan(settings.frame.maxX, title.frame.midX)
            XCTAssertFalse(app.buttons["together.brand-mascot.profile"].exists)
            if name == "截图" {
                XCTAssertTrue(subtitle.waitForExistence(timeout: 3))
                XCTAssertTrue(subtitle.label.contains("项未完成"))
                XCTAssertFalse(app.navigationBars.buttons["筛选截图"].exists)
            } else {
                XCTAssertTrue(subtitle.waitForNonExistence(timeout: 3))
            }
            settings.tap()
            XCTAssertTrue(app.staticTexts["任务记录"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(tab.isSelected)
        }
    }

    @MainActor
    func testGalleryReturnsThroughTheHomeNavigationBar() throws {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["截图"].tap()
        let nav = app.navigationBars
        let title = nav.staticTexts["together.home.title"]
        let subtitle = nav.staticTexts["together.home.subtitle"]
        XCTAssertTrue(title.wait(for: \.label, toEqual: "截图", timeout: 3))
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "查看截图，")).firstMatch
        try XCTSkipUnless(tile.waitForExistence(timeout: 3), "需要带截图的待办")
        XCTAssertTrue(subtitle.waitForExistence(timeout: 3))
        let summary = subtitle.label
        let add = app.buttons["together.bottom-toolbar.add"]
        XCTAssertTrue(add.isHittable)
        let addFrame = add.frame
        tile.tap()
        XCTAssertTrue(tabs.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["待办截图"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.toolbars.firstMatch.exists)
        let toggle = app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "完成待办，", "恢复待办，"
        )).firstMatch
        XCTAssertFalse(toggle.exists)
        XCTAssertFalse(app.buttons["together.screenshot.share"].exists)
        XCTAssertFalse(app.buttons["分享当前截图"].exists)
        XCTAssertFalse(add.exists)
        let back = nav.buttons.firstMatch
        XCTAssertTrue(back.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertEqual(nav.count, 1)
        XCTAssertFalse(nav.buttons["together.home.settings"].exists)
        XCTAssertTrue(subtitle.label.contains("加入"))
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 3)
        XCTAssertEqual(subtitle.frame.midX, title.frame.midX, accuracy: 3)
        back.tap()
        XCTAssertTrue(nav.buttons["together.home.settings"].wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertTrue(title.wait(for: \.label, toEqual: "截图", timeout: 3))
        XCTAssertTrue(subtitle.wait(for: \.label, toEqual: summary, timeout: 3))
        XCTAssertTrue(add.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertEqual(add.frame.midX, addFrame.midX, accuracy: 1)
        XCTAssertEqual(add.frame.midY, addFrame.midY, accuracy: 1)
        XCTAssertTrue(tabs.buttons["截图"].isSelected)
        XCTAssertTrue(toggle.waitForExistence(timeout: 3))
        tile.press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["删除待办和截图"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["分享截图"].exists)
    }

    @MainActor
    func testTabDragCommitsAtReleaseAndCancelsOverAdd() {
        let app = XCUIApplication()
        app.launch()
        let bar = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        let routines = bar.buttons["定期"]
        bar.buttons["待办"].press(forDuration: 0.4, thenDragTo: routines)
        XCTAssertTrue(routines.wait(for: \.isSelected, toEqual: true, timeout: 3))
        let add = app.buttons["together.bottom-toolbar.add"]
        XCTAssertTrue(add.wait(for: \.label, toEqual: "新建定期任务", timeout: 3))
        routines.press(forDuration: 0.4, thenDragTo: add)
        XCTAssertTrue(routines.isSelected)
        XCTAssertTrue(add.isHittable)
        XCTAssertFalse(app.descendants(matching: .any)["together.task-creation.title"].exists)
        routines.press(forDuration: 0.4, thenDragTo: bar.buttons["截图"])
        XCTAssertTrue(bar.buttons["截图"].wait(for: \.isSelected, toEqual: true, timeout: 3))
        XCTAssertTrue(add.wait(for: \.label, toEqual: "新建待办", timeout: 3))
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
