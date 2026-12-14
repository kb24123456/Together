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
            // Truncation can leave the full accessibility label in an icon-sized slot.
            XCTAssertGreaterThan(pageTitle.frame.width, 44)
            XCTAssertLessThan(pageTitle.frame.midX, app.frame.midX)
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
