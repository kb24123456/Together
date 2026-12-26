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
    func testRightDragEndingInsideTitleOnlyRevealsSnoozeAndDelete() throws {
        try checkTaskSwipe(right: true, actions: ["snooze", "delete"])
    }

    @MainActor
    func testLeftDragEndingInsideTitleOnlyRevealsUrgencyAndFollow() throws {
        try checkTaskSwipe(right: false, actions: ["urgent", "follow"])
    }

    @MainActor
    private func checkTaskSwipe(right: Bool, actions: [String]) throws {
        let app = XCUIApplication()
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label == %@", "展开任务")).firstMatch
        try XCTSkipUnless(row.wait(for: \.isHittable, toEqual: true, timeout: 10), "需要可见的普通待办")
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: right ? 0.15 : 0.85, dy: 0.5))
        let end = row.coordinate(withNormalizedOffset: CGVector(dx: right ? 0.85 : 0.15, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
        for name in actions {
            let button = app.buttons["together.swipe.\(name)"]
            XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 3))
            XCTAssertEqual(button.staticTexts.count, 0)
            if !right {
                XCTAssertGreaterThanOrEqual(button.frame.width, 44)
                XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            }
            switch name {
            case "snooze":
                XCTAssertTrue(button.label.hasPrefix("推迟到") && button.label.contains("年"))
            case "delete":
                XCTAssertEqual(button.label, "删除")
            case "urgent":
                XCTAssertTrue(["设为紧急", "取消紧急"].contains(button.label))
            case "follow":
                XCTAssertTrue(["关注任务", "取消关注"].contains(button.label))
            default:
                XCTFail("未知滑动操作 \(name)")
            }
        }
        if !right {
            let follow = app.buttons["together.swipe.follow"]
            let urgent = app.buttons["together.swipe.urgent"]
            XCTAssertLessThanOrEqual(follow.frame.maxX, urgent.frame.minX)
            // Reverse over the same row without tapping either action.
            let point = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: 60, dy: follow.frame.midY))
            let endPoint = point.withOffset(CGVector(dx: min(220, app.frame.width - 90), dy: 0))
            point.press(forDuration: 0.05, thenDragTo: endPoint, withVelocity: .fast, thenHoldForDuration: 0.2)
            XCTAssertTrue(follow.waitForNonExistence(timeout: 2))
            XCTAssertFalse(urgent.exists)
            let snooze = app.buttons["together.swipe.snooze"]
            XCTAssertFalse(snooze.waitForExistence(timeout: 0.5) && snooze.isHittable)
            let delete = app.buttons["together.swipe.delete"]
            XCTAssertFalse(delete.exists && delete.isHittable)
            // The row must also keep receiving events after the first movement
            // of a slow drag, including after closing a previous reveal.
            endPoint.press(forDuration: 0.05, thenDragTo: point, withVelocity: .slow, thenHoldForDuration: 0.15)
            XCTAssertTrue(follow.wait(for: \.isHittable, toEqual: true, timeout: 2))
            XCTAssertTrue(urgent.isHittable)
            point.press(forDuration: 0.05, thenDragTo: endPoint)
            XCTAssertTrue(follow.waitForNonExistence(timeout: 2))
            XCTAssertFalse(snooze.exists && snooze.isHittable)
            // A new touch on the closed row should still reach the native actions.
            point.press(forDuration: 0.05, thenDragTo: endPoint)
            XCTAssertTrue(snooze.wait(for: \.isHittable, toEqual: true, timeout: 2))
        }
        XCTAssertFalse(app.buttons["together.todo.edit"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["together.task-detail.title"].exists)
    }

    @MainActor
    func testTodoExpandsInlineWithoutShowingKeyboard() throws {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["待办"].tap()
        let source = app.buttons.matching(NSPredicate(format: "label == %@", "展开任务")).firstMatch
        try XCTSkipUnless(source.wait(for: \.isHittable, toEqual: true, timeout: 5), "需要可见的未完成待办")
        let edit = app.buttons["together.todo.edit"]
        let title = app.descendants(matching: .any)["together.task-detail.title"]
        source.tap()
        XCTAssertTrue(edit.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertFalse(title.exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertTrue(app.buttons["together.home.settings"].isHittable)
        XCTAssertTrue(tabs.buttons["待办"].isHittable)
        XCTAssertTrue(app.buttons["紧急"].exists)
        app.buttons["收起任务"].tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    @MainActor
    func testLowestVisibleTodoRevealsActionsAboveTabs() throws {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["待办"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "label == %@", "展开任务"))
        try XCTSkipUnless(rows.firstMatch.waitForExistence(timeout: 5), "需要未完成待办")
        let bottom = tabs.frame.minY
        let visible = rows.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.midY < bottom }
        guard let lowest = visible.max(by: { $0.frame.midY < $1.frame.midY }),
              lowest.frame.maxY > bottom - 120 else { throw XCTSkip("需要底栏附近的待办") }
        lowest.tap()

        let urgent = app.buttons["紧急"]
        XCTAssertTrue(urgent.wait(for: \.isHittable, toEqual: true, timeout: 3))
        let follow = app.buttons.matching(NSPredicate(format: "label IN %@", ["关注任务", "已关注"])).firstMatch
        XCTAssertTrue(follow.wait(for: \.isHittable, toEqual: true, timeout: 3))
        // A hittable control can still be almost white under the bar's gradient.
        let clearEdge = bottom - (app.frame.height > app.frame.width ? 48 : 32)
        let aboveGradient = NSPredicate { element, _ in
            guard let button = element as? XCUIElement else { return false }
            return button.isHittable && button.frame.maxY < clearEdge
        }
        wait(for: [urgent, follow].map {
            XCTNSPredicateExpectation(predicate: aboveGradient, object: $0)
        }, timeout: 3)
        XCTAssertLessThan(urgent.frame.midX, follow.frame.midX)
        XCTAssertLessThan(app.frame.maxX - follow.frame.maxX, 32)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    @MainActor
    func testFirstTapOnAnotherTaskOnlyClosesOpenRow() throws {
        let app = XCUIApplication()
        app.launch()
        let rows = app.buttons.matching(NSPredicate(format: "label == %@", "展开任务"))
        try XCTSkipUnless(rows.firstMatch.wait(for: \.isHittable, toEqual: true, timeout: 10), "需要未完成待办")
        try XCTSkipUnless(rows.count >= 2, "需要至少两条待办")
        rows.firstMatch.tap()
        let edit = app.buttons["together.todo.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
        let others = app.buttons.matching(identifier: "together.todo.dismiss")
        guard let other = others.allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            throw XCTSkip("展开后需要另一条可见待办")
        }
        other.tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
        XCTAssertTrue(others.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(rows.count, 2)
        rows.element(boundBy: 1).tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
    }

    @MainActor
    func testTitleUnfollowPreservesExpandedAndCollapsedRows() throws {
        let app = XCUIApplication()
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label == %@", "展开任务")).firstMatch
        try XCTSkipUnless(row.wait(for: \.isHittable, toEqual: true, timeout: 10), "需要可见的普通待办")
        let ball = app.buttons["together.todo.titleUnfollow"]
        try XCTSkipUnless(!ball.exists, "需要没有已关注任务的测试列表")
        row.tap()
        let footer = app.buttons["together.todo.followToggle"]
        let edit = app.buttons["together.todo.edit"]
        try XCTSkipUnless(footer.wait(for: \.isHittable, toEqual: true, timeout: 3), "需要可关注的任务")
        for expanded in [true, false] {
            footer.tap()
            XCTAssertTrue(ball.wait(for: \.isHittable, toEqual: true, timeout: 3))
            XCTAssertTrue(footer.wait(for: \.isEnabled, toEqual: true, timeout: 3))
            if !expanded {
                // The center of the title column can fall on the follow button.
                app.buttons["收起任务"].coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
                XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
            }
            XCTAssertGreaterThanOrEqual(ball.frame.width, 44)
            XCTAssertGreaterThanOrEqual(ball.frame.height, 44)
            ball.tap()
            XCTAssertTrue(ball.waitForNonExistence(timeout: 3))
            if expanded {
                XCTAssertTrue(footer.wait(for: \.isEnabled, toEqual: true, timeout: 3))
                XCTAssertEqual(footer.value as? String, "已关闭")
                XCTAssertTrue(edit.isHittable)
            } else {
                XCTAssertFalse(edit.waitForExistence(timeout: 0.6))
            }
        }
    }

    @MainActor
    func testTitleFlagClearsUrgencyWithoutTogglingDisclosureOrFollow() throws {
        let app = XCUIApplication()
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label == %@", "展开任务")).firstMatch
        try XCTSkipUnless(row.wait(for: \.isHittable, toEqual: true, timeout: 10), "需要可见的普通待办")
        let flag = app.buttons["together.todo.titleClearUrgency"]
        let ball = app.buttons["together.todo.titleUnfollow"]
        try XCTSkipUnless(!flag.exists && !ball.exists, "需要没有紧急或已关注任务的测试列表")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        let urgent = app.buttons["紧急"]
        let follow = app.buttons["together.todo.followToggle"]
        let edit = app.buttons["together.todo.edit"]
        try XCTSkipUnless(follow.wait(for: \.isHittable, toEqual: true, timeout: 3), "需要可关注的任务")
        follow.tap()
        XCTAssertTrue(ball.waitForExistence(timeout: 3))
        for expanded in [true, false] {
            XCTAssertTrue(urgent.wait(for: \.isEnabled, toEqual: true, timeout: 3))
            urgent.tap()
            XCTAssertTrue(flag.wait(for: \.isHittable, toEqual: true, timeout: 3))
            if !expanded {
                app.buttons["收起任务"].coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
                XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
            }
            XCTAssertGreaterThanOrEqual(flag.frame.width, 44)
            XCTAssertGreaterThanOrEqual(flag.frame.height, 44)
            XCTAssertFalse(flag.frame.intersects(ball.frame))
            flag.tap()
            XCTAssertTrue(flag.waitForNonExistence(timeout: 3))
            XCTAssertTrue(ball.exists)
            if expanded {
                XCTAssertEqual(urgent.value as? String, "已关闭")
                XCTAssertTrue(edit.isHittable)
            } else {
                XCTAssertFalse(edit.waitForExistence(timeout: 0.6))
            }
        }
        ball.tap()
        XCTAssertTrue(ball.waitForNonExistence(timeout: 3))
    }

    @MainActor
    func testInlineUrgencyDoesNotReplaceEditorOrPromptOnCollapse() throws {
        let app = XCUIApplication()
        app.launch()
        let source = app.buttons.matching(NSPredicate(format: "label == %@", "展开任务")).firstMatch
        try XCTSkipUnless(source.wait(for: \.isHittable, toEqual: true, timeout: 10), "需要可见的未完成待办")
        source.tap()
        let urgent = app.buttons["紧急"]
        try XCTSkipUnless(urgent.wait(for: \.isHittable, toEqual: true, timeout: 3), "快捷属性栏需要在可见区域")
        let initial = urgent.value as? String
        let edit = app.buttons["together.todo.edit"]
        XCTAssertEqual(edit.label, "编辑")
        urgent.tap()
        XCTAssertTrue(edit.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertNotEqual(urgent.value as? String, initial)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertFalse(app.buttons["together.todo.save"].exists)
        urgent.tap()
        XCTAssertEqual(urgent.value as? String, initial)
        app.buttons["收起任务"].tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.buttons["放弃更改"].exists)
    }

    @MainActor
    func testTodoEditCapsuleOpensFullEditorAndCancelReturnsToRow() throws {
        let app = XCUIApplication()
        app.launch()
        let source = app.buttons.matching(NSPredicate(format: "label == %@", "展开任务")).firstMatch
        try XCTSkipUnless(source.wait(for: \.isHittable, toEqual: true, timeout: 10), "需要可见的未完成待办")
        source.tap()
        let edit = app.buttons["together.todo.edit"]
        XCTAssertTrue(edit.wait(for: \.isHittable, toEqual: true, timeout: 3))
        edit.tap()
        let title = app.descendants(matching: .any)["together.task-detail.title"]
        XCTAssertTrue(title.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertTrue(app.navigationBars.buttons["确认"].exists)
        app.navigationBars.buttons["取消"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 3))
        XCTAssertTrue(edit.wait(for: \.isHittable, toEqual: true, timeout: 3))
    }

    @MainActor
    func testCompletionPagesAndReviewReturnToExpandedMenu() {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["待办"].tap()
        let trigger = app.buttons["together.completion.menu"]
        XCTAssertTrue(trigger.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let source = trigger.frame
        XCTAssertGreaterThanOrEqual(source.height, 44)
        let date = app.descendants(matching: .any)["together.home.current-date"]
        if date.exists, date.frame.height < 44 {
            XCTAssertEqual(source.midY, date.frame.midY, accuracy: 3)
            XCTAssertGreaterThan(source.minX, date.frame.maxX)
        }
        trigger.tap()

        let review = app.buttons["together.completion.review"]
        for (scope, title) in [("today", "今天已完成"), ("week", "本周已完成")] {
            let action = app.buttons["together.completion.\(scope)"]
            XCTAssertTrue(action.wait(for: \.isHittable, toEqual: true, timeout: 5))
            let original = action.frame
            action.tap()
            let bar = app.navigationBars[title]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertTrue(app.descendants(matching: .any)["together.completion.page.\(scope)"].exists)
            let empty = app.staticTexts[scope == "today" ? "今天还没有完成任务" : "本周还没有完成任务"]
            let restore = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@", "together.completed.restore."
            )).firstMatch
            if !restore.waitForExistence(timeout: 2) {
                XCTAssertTrue(empty.exists)
            } else {
                XCTAssertTrue(restore.isHittable)
                XCTAssertTrue(restore.label.hasPrefix("恢复待办，"))
                XCTAssertGreaterThanOrEqual(restore.frame.height, 44)
            }
            XCTAssertLessThan(bar.frame.minY, app.frame.height * 0.25)
            bar.buttons.firstMatch.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertTrue(action.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertEqual(action.frame.midX, original.midX, accuracy: 2)
            XCTAssertEqual(action.frame.midY, original.midY, accuracy: 2)
        }
        review.tap()
        let heading = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "执行回顾")).firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(review.wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.68)).tap()
        XCTAssertTrue(trigger.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(trigger.frame.maxX, source.maxX, accuracy: 2)
        XCTAssertEqual(trigger.frame.midY, source.midY, accuracy: 2)

        // The same trigger must still own the full touch target after the return and collapse.
        XCTAssertGreaterThanOrEqual(trigger.frame.height, 44)
        trigger.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(review.wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.68)).tap()
        XCTAssertTrue(trigger.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    @MainActor
    func testCompletionMenuDragCancelsOutsideAndCommitsFinalRow() {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["待办"].tap()
        let trigger = app.buttons["together.completion.menu"]
        XCTAssertTrue(trigger.wait(for: \.isHittable, toEqual: true, timeout: 5))
        trigger.tap()
        let today = app.buttons["together.completion.today"]
        let week = app.buttons["together.completion.week"]
        XCTAssertTrue(today.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let start = today.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.72))
        start.press(forDuration: 0.2, thenDragTo: outside)
        XCTAssertTrue(week.isHittable)
        XCTAssertFalse(app.navigationBars["今天已完成"].exists)
        start.press(forDuration: 0.2, thenDragTo: week.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        XCTAssertTrue(app.navigationBars["本周已完成"].waitForExistence(timeout: 5))
        app.navigationBars["本周已完成"].buttons.firstMatch.tap()
        XCTAssertTrue(today.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    @MainActor
    func testSettingsTapClosesCompletionMenuBeforeOpeningProfile() {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["待办"].tap()
        let settings = app.navigationBars.buttons["together.home.settings"]
        XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let location = settings.frame
        let trigger = app.buttons["together.completion.menu"]
        XCTAssertTrue(trigger.wait(for: \.isHittable, toEqual: true, timeout: 5))
        trigger.tap()
        let today = app.buttons["together.completion.today"]
        XCTAssertTrue(today.wait(for: \.isHittable, toEqual: true, timeout: 5))
        // The modal menu owns accessibility focus, so use the physical toolbar location.
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: location.midX, dy: location.midY)).tap()
        XCTAssertTrue(trigger.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(app.navigationBars.buttons["together.settings.close"].exists)
        settings.tap()
        XCTAssertTrue(app.navigationBars.buttons["together.settings.close"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testHomeMascotOffersTheatreAndReturnsToTheSameTab() {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["定期"].tap()
        let ball = app.buttons["together.home.mascot"]
        XCTAssertTrue(ball.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertGreaterThanOrEqual(ball.frame.width, 44)
        XCTAssertGreaterThanOrEqual(ball.frame.height, 44)
        ball.tap()
        let shortcut = app.buttons["together.home.mascot.theatre"]
        // The static policy bypasses the animated greeting.
        if shortcut.wait(for: \.isHittable, toEqual: true, timeout: 1.5) {
            shortcut.tap()
        }
        let theatre = app.navigationBars["小球剧场"]
        XCTAssertTrue(theatre.waitForExistence(timeout: 4))
        theatre.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["together.home.title"].wait(for: \.label, toEqual: "定期", timeout: 5))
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
            XCTAssertTrue(subtitle.waitForNonExistence(timeout: 3))
            if name == "截图" {
                XCTAssertTrue(app.buttons["together.screenshots.pending"].waitForExistence(timeout: 3))
                XCTAssertTrue(app.buttons["together.screenshots.completed"].exists)
                XCTAssertFalse(app.navigationBars.buttons["筛选截图"].exists)
            }
            settings.tap()
            let close = app.navigationBars.buttons["together.settings.close"]
            XCTAssertTrue(close.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(app.staticTexts["提醒"].exists)
            XCTAssertFalse(app.buttons["执行回顾"].exists)
            XCTAssertFalse(app.buttons["together.home.settings"].exists)
            close.tap()
            XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(tab.isSelected)
        }
    }

    @MainActor
    func testExportStopsAtPrivacyConfirmation() {
        let app = XCUIApplication()
        app.launch()
        let settings = app.navigationBars.buttons["together.home.settings"]
        XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 10))
        settings.tap()
        let data = app.buttons["together.settings.data"]
        XCTAssertTrue(data.waitForExistence(timeout: 5))
        for _ in 0..<4 where !data.isHittable { app.swipeUp() }
        data.tap()
        let export = app.buttons["together.settings.export"]
        XCTAssertTrue(export.wait(for: \.isHittable, toEqual: true, timeout: 5))
        export.tap()
        let alert = app.alerts["导出任务数据？"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        alert.buttons["取消"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 3))
        XCTAssertTrue(export.isHittable)
    }

    @MainActor
    func testSettingsGuideShowsShortcutNamesAndReturns() {
        let app = XCUIApplication()
        app.launch()
        let settings = app.navigationBars.buttons["together.home.settings"]
        XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 10))
        settings.tap()
        let guide = app.buttons["together.settings.guide"]
        XCTAssertTrue(guide.waitForExistence(timeout: 5))
        for _ in 0..<4 where !guide.isHittable { app.swipeUp() }
        guide.tap()
        XCTAssertTrue(app.staticTexts["一二快速记"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["截屏记待办"].exists)
        XCTAssertTrue(app.staticTexts["今日概览小组件"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(guide.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    @MainActor
    func testSettingsOpensAllHistoryAndReturnsToSettings() {
        let app = XCUIApplication()
        app.launch()
        let settings = app.navigationBars.buttons["together.home.settings"]
        XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 10))
        settings.tap()
        let history = app.buttons["together.settings.history"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        if !history.isHittable { app.swipeUp() }
        history.tap()
        let filter = app.navigationBars.buttons["快捷筛选"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        XCTAssertEqual(filter.value as? String, "全部")
        app.navigationBars.buttons.firstMatch.tap()
        let close = app.navigationBars.buttons["together.settings.close"]
        XCTAssertTrue(close.wait(for: \.isHittable, toEqual: true, timeout: 5))
        close.tap()
        XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    @MainActor
    func testGalleryPreviewClosesInPlaceWithoutPushingADetail() throws {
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
        let caption = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "together.screenshots.caption.")).firstMatch
        let checkbox = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "完成待办，")).firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 3))
        XCTAssertTrue(checkbox.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(caption.frame.minY, tile.frame.maxY - 1)
        XCTAssertGreaterThanOrEqual(caption.frame.height, 44)
        XCTAssertGreaterThanOrEqual(checkbox.frame.width, 44)
        XCTAssertGreaterThanOrEqual(checkbox.frame.height, 44)
        XCTAssertGreaterThanOrEqual(checkbox.frame.minX, caption.frame.maxX - 1)
        XCTAssertFalse(subtitle.exists)
        let pending = app.buttons["together.screenshots.pending"]
        XCTAssertTrue(pending.isSelected)
        let add = app.buttons["together.bottom-toolbar.add"]
        XCTAssertTrue(add.isHittable)
        let addFrame = add.frame
        tile.tap()
        XCTAssertTrue(tabs.waitForNonExistence(timeout: 3))
        let image = app.descendants(matching: .any)["待办截图"]
        XCTAssertTrue(image.waitForExistence(timeout: 3))
        XCTAssertTrue((image.value as? String)?.contains("加入") == true)
        XCTAssertFalse(app.toolbars.firstMatch.exists)
        let toggle = app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "完成待办，", "恢复待办，"
        )).firstMatch
        XCTAssertFalse(toggle.exists)
        XCTAssertFalse(app.buttons["together.screenshot.share"].exists)
        XCTAssertFalse(app.buttons["分享当前截图"].exists)
        XCTAssertFalse(add.exists)
        XCTAssertTrue(nav.buttons.allElementsBoundByIndex.allSatisfy { !$0.isHittable })
        image.tap()
        XCTAssertTrue(image.waitForNonExistence(timeout: 3))
        XCTAssertTrue(nav.buttons["together.home.settings"].wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertTrue(title.wait(for: \.label, toEqual: "截图", timeout: 3))
        XCTAssertTrue(subtitle.waitForNonExistence(timeout: 3))
        XCTAssertTrue(pending.wait(for: \.isSelected, toEqual: true, timeout: 3))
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
    func testScreenshotScopesSwitchInPlaceWithStableLabels() {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["截图"].tap()
        let pending = app.buttons["together.screenshots.pending"]
        let completed = app.buttons["together.screenshots.completed"]
        XCTAssertTrue(pending.wait(for: \.isSelected, toEqual: true, timeout: 3))
        XCTAssertFalse(completed.isSelected)
        XCTAssertEqual(pending.label, "待处理")
        XCTAssertEqual(completed.label, "已完成")
        let left = pending.frame, right = completed.frame
        XCTAssertGreaterThanOrEqual(left.height, 44)
        XCTAssertGreaterThanOrEqual(right.height, 44)
        XCTAssertLessThanOrEqual(left.maxX, right.minX)
        for target in [pending, completed, completed, pending, completed, pending] {
            target.tap()
            XCTAssertTrue(target.wait(for: \.isSelected, toEqual: true, timeout: 3))
            XCTAssertNotEqual(pending.isSelected, completed.isSelected)
            XCTAssertTrue(tabs.buttons["截图"].isHittable)
            XCTAssertFalse(app.navigationBars.staticTexts["together.home.subtitle"].exists)
            XCTAssertEqual(pending.frame.midX, left.midX, accuracy: 1)
            XCTAssertEqual(completed.frame.midX, right.midX, accuracy: 1)
        }
    }

    @MainActor
    func testScreenshotScopesScrollAwayAndReturnWithGallery() throws {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        let screenshots = tabs.buttons["截图"]
        screenshots.tap()
        let completed = app.buttons["together.screenshots.completed"]
        XCTAssertTrue(completed.waitForExistence(timeout: 3))
        completed.tap()
        XCTAssertTrue(completed.wait(for: \.isSelected, toEqual: true, timeout: 3))
        let count = (completed.value as? String).flatMap { Int($0.filter(\.isNumber)) } ?? 0
        try XCTSkipUnless(count >= 16, "需要足够的已完成截图使画布超出屏幕")
        let originalFrame = completed.frame
        app.swipeUp()
        XCTAssertTrue(completed.wait(for: \.isHittable, toEqual: false, timeout: 3))
        XCTAssertTrue(app.navigationBars.staticTexts["together.home.title"].isHittable)
        screenshots.tap()
        XCTAssertTrue(completed.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertTrue(completed.isSelected)
        XCTAssertTrue(completed.wait(for: \.frame, toEqual: originalFrame, timeout: 3))
    }

    @MainActor
    func testCompletedScreenshotReturnsToItsScope() throws {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.descendants(matching: .any)["together.home.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons["截图"].tap()
        let completed = app.buttons["together.screenshots.completed"]
        XCTAssertTrue(completed.waitForExistence(timeout: 3))
        let restore = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复待办，")).firstMatch
        XCTAssertFalse(restore.exists)
        completed.tap()
        XCTAssertTrue(completed.wait(for: \.isSelected, toEqual: true, timeout: 3))
        if app.staticTexts["暂无已完成截图"].exists {
            throw XCTSkip("需要有已完成截图")
        }
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "查看截图，")).firstMatch
        XCTAssertTrue(tile.wait(for: \.isHittable, toEqual: true, timeout: 3))
        let caption = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "together.screenshots.caption.")).firstMatch
        XCTAssertTrue(caption.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertEqual(caption.value as? String, "已完成")
        XCTAssertGreaterThanOrEqual(caption.frame.minY, tile.frame.maxY - 1)
        XCTAssertEqual(caption.frame.width, tile.frame.width, accuracy: 1)
        XCTAssertFalse(restore.exists)
        caption.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.buttons["恢复为未完成"].waitForExistence(timeout: 3))
        alert.buttons["关闭"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 3))
        XCTAssertTrue(tile.wait(for: \.isHittable, toEqual: true, timeout: 3))
        tile.tap()
        let image = app.descendants(matching: .any)["待办截图"]
        XCTAssertTrue(image.waitForExistence(timeout: 3))
        image.tap()
        XCTAssertTrue(completed.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertTrue(completed.isSelected)
        app.buttons["together.screenshots.pending"].tap()
        XCTAssertTrue(app.buttons["together.screenshots.pending"].wait(for: \.isSelected, toEqual: true, timeout: 3))
        XCTAssertFalse(restore.exists)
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
