import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Together

@MainActor
@Suite("待办行内快捷操作")
struct TodoQuickChangeTests {
    private func alpha(_ image: CGImage, x: Int, y: Int) throws -> UInt8 {
        let pixel = try #require(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        let context = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return try #require(context.data).load(fromByteOffset: 3, as: UInt8.self)
    }

    @Test func shadowLeavesTheCardClearEvenBeforeItsFillAppears() throws {
        for height in [76, 260] {
            let renderer = ImageRenderer(content: TodoInlineSurface.outerShadow
                .frame(width: 300, height: CGFloat(height)).padding(32))
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(try alpha(image, x: 182, y: 32 + height / 2) == 0)
            #expect(try alpha(image, x: 36, y: 32 + height / 2) == 0)
            #expect(try alpha(image, x: 182, y: 36 + height) > 0)
        }
    }

    @Test func inlinePillsShareTheSurfaceCornerInsetAndKeepTheirHitTargets() {
        let radius = TaskAttributeToolbarMetrics.labelHeight / 2
        let hitRadius = TaskAttributeToolbarMetrics.rowHeight / 2
        #expect(hitRadius >= 22)
        #expect(TodoInlineLayout.edgeInset == 16)
        #expect(TodoInlineLayout.cornerRadius == 33)
        #expect(TodoInlineLayout.edgeInset + radius == TodoInlineLayout.cornerRadius)
        #expect(TodoInlineLayout.verticalInset + hitRadius == TodoInlineLayout.cornerRadius)
        #expect(TodoInlineLayout.edgeInset - TodoInlineLayout.hitSlop == TodoInlineLayout.verticalInset)
    }

    @Test func footerFocusTracksDisclosureDepthWithABoundedDuration() {
        let short = TodoDisclosureMotion.focusDuration(subtaskCount: 0)
        let medium = TodoDisclosureMotion.focusDuration(subtaskCount: 3)
        let long = TodoDisclosureMotion.focusDuration(subtaskCount: 6)
        #expect(short < medium)
        #expect(medium == TodoDisclosureMotion.openDuration)
        #expect(medium < long)
        #expect(TodoDisclosureMotion.focusDuration(subtaskCount: 1_000) == long)
    }

    @Test func disclosureRetainsNoteAndOnlyReplacesSummary() {
        let summary = "子任务 3/3"
        for notes in [" 联系客户 ", String(repeating: "很长的备注", count: 40)] {
            let closed = HomeTimelineRowDisplayText(notes: notes, properties: summary, expanded: false)
            let open = HomeTimelineRowDisplayText(notes: notes, properties: summary, expanded: true)
            #expect(closed.note == notes.trimmingCharacters(in: .whitespaces))
            #expect(closed.note == open.note)
            #expect(closed.summary == summary)
            #expect(open.summary == nil)
            #expect(open.primarySubtitle == closed.primarySubtitle)
        }
    }

    @Test func disclosureDoesNotDuplicatePropertiesWhenNoteIsMissing() {
        let closed = HomeTimelineRowDisplayText(notes: nil, properties: "子任务 0/2", expanded: false)
        #expect(closed.primarySubtitle == "子任务 0/2")
        #expect(closed.propertyText == nil)
        let open = HomeTimelineRowDisplayText(notes: "  ", properties: "子任务 0/2", expanded: true)
        #expect(open.primarySubtitle.isEmpty)
        #expect(open.note == nil)
        #expect(open.summary == nil)
    }

    @Test func disclosureReservesOnlyMissingBottomBarSpace() {
        let behavior = TodoDisclosureScrollBehavior(dateBarBottom: 160, bottomBarTop: 730)
        let row = CGRect(x: 0, y: 500, width: 402, height: 140)
        #expect(behavior.bottomPadding(viewportBottom: 874) == 168)
        #expect(behavior.bottomPadding(viewportBottom: 730) == 24)
        #expect(behavior.bottomPadding(viewportBottom: 690) == 0)
        // 546pt of clear space, whether the tab container passes on the inset or not.
        for height: CGFloat in [546, 570, 624, 680] {
            let target = behavior.disclosureRect(row, viewport: height)
            #expect(target.minY == row.minY)
            #expect(target.maxY - height == row.maxY - 546)
            #expect(behavior.trailingSpace(viewport: height) >= target.maxY - row.maxY)
        }
        #expect(behavior.disclosureRect(row, viewport: 520) == row)
        let long = CGRect(x: 0, y: 300, width: 402, height: 940)
        let tail = behavior.disclosureRect(long, viewport: 680)
        #expect(tail.height == 680)
        #expect(tail.minY == long.maxY - 546)
    }

    @Test func collapseOnlyMovesPastTheCompactScrollBoundary() {
        func geometry(_ height: CGFloat, _ distance: CGFloat) -> ScrollGeometry {
            ScrollGeometry(contentOffset: CGPoint(x: 0, y: distance - 60),
                           contentSize: CGSize(width: 390, height: height),
                           contentInsets: EdgeInsets(top: 60, leading: 0, bottom: 90, trailing: 0),
                           containerSize: CGSize(width: 390, height: 700))
        }
        typealias Behavior = TodoDisclosureScrollBehavior
        let short = Behavior.compactRange(geometry(764, 0))
        #expect(short == 0)
        #expect(Behavior.collapseReturn(geometry(1200, 0), compactRange: short) == nil)
        #expect(Behavior.collapseReturn(geometry(1200, 84), compactRange: short) == .init(minimumHeight: 1200, targetY: 0))
        let long = Behavior.compactRange(geometry(2400, 0))
        #expect(long == 1700)
        for distance: CGFloat in [-10, 500, 1690, 1700, 1700.3] {
            #expect(Behavior.collapseReturn(geometry(3100, distance), compactRange: long) == nil)
        }
        // 97pt beyond the compact end, less than the combined bar insets.
        // Counting those insets twice let this viewport snap during collapse.
        for distance: CGFloat in [1701, 1797, 1900] {
            let target = Behavior.collapseReturn(geometry(3100, distance), compactRange: long)
            #expect(target == .init(minimumHeight: 3100, targetY: 1700))
        }
    }

    @Test func elapsedTimeUsesActualDuration() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
        #expect(TodoElapsedTime.label(since: start, now: start - 10) == "刚刚创建")
        #expect(TodoElapsedTime.label(since: start, now: start + 59) == "刚刚创建")
        #expect(TodoElapsedTime.label(since: start, now: start + 60) == "创建至今 1分钟")
        #expect(TodoElapsedTime.label(since: start, now: start + 58 * 3600) == "创建至今 2天10小时")
    }

    @Test func completionTargetsStableIDAndPreservesTextAndSource() {
        let first = TaskSubtaskDraft(title: "核对", sortOrder: 0)
        let second = TaskSubtaskDraft(title: "核对", sortOrder: 1, sourceTaskID: UUID(), sourceNotes: "来源")
        var draft = TaskDraft(title: "项目", notes: "保留备注", subtasks: [first, second])
        let original = draft
        let change = TodoQuickChange.subtask(second.id, completed: true)
        change.apply(to: &draft)
        change.apply(to: &draft)
        var expected = original
        expected.subtasks[1].isCompleted = true
        #expect(draft == expected)
        TodoQuickChange.subtask(second.id, completed: false).apply(to: &draft)
        #expect(draft == original)
    }

    @Test func missingSubtaskDoesNotMutateParent() {
        var draft = TaskDraft(title: "任务", subtasks: [TaskSubtaskDraft(title: "检查")])
        let original = draft
        TodoQuickChange.subtask(UUID(), completed: true).apply(to: &draft)
        #expect(draft == original)
    }

    @Test func dateChangeCombinesSelectedDayAndClockAndMaintainsReminder() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        let day = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 2)))
        let clock = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9, minute: 35)))
        var draft = TaskDraft(title: "回访")
        TodoQuickChange.schedule(date: day, time: clock, reminderOffset: 900).apply(to: &draft, calendar: calendar)
        let due = day.addingTimeInterval(9 * 3600 + 35 * 60)
        #expect(draft.dueAt == due)
        #expect(draft.hasExplicitTime)
        #expect(draft.remindAt == due.addingTimeInterval(-900))
        TodoQuickChange.clearReminder.apply(to: &draft, calendar: calendar)
        #expect(draft.remindAt == nil)
        #expect(draft.hasExplicitTime && draft.dueAt == due)
        draft.remindAt = due
        TodoQuickChange.clearTime.apply(to: &draft, calendar: calendar)
        #expect(!draft.hasExplicitTime && draft.dueAt == day)
        #expect(draft.remindAt == nil)
    }

    @Test func dateOnlyAndUrgencyDoNotCreateATimeOrReminder() {
        let day = Calendar.current.startOfDay(for: Date())
        var draft = TaskDraft(title: "核对", notes: "原文", dueAt: day, hasExplicitTime: true, remindAt: day)
        TodoQuickChange.schedule(date: day, time: nil, reminderOffset: 600).apply(to: &draft)
        TodoQuickChange.urgent(true).apply(to: &draft)
        #expect(draft == TaskDraft(title: "核对", notes: "原文", dueAt: day, isUrgent: true))
    }

    @Test func newTapsRemainVisibleWhenFirstWriteFinishes() {
        let child = TaskSubtaskDraft(title: "校对")
        let base = TaskDraft(title: "任务", subtasks: [child])
        var queue = TodoQuickQueue()
        queue.append(.subtask(child.id, completed: true))
        let first = queue
        queue.append(.subtask(child.id, completed: false))
        queue.append(.urgent(true))
        let saved = first.applying(to: base)
        #expect(saved.subtasks[0].isCompleted)
        queue.finish(first.changes.count)
        let visible = queue.applying(to: saved)
        #expect(!visible.subtasks[0].isCompleted)
        #expect(visible.isUrgent)
        #expect(queue.changes.count == 2)
    }

    @Test func failedWriteRollsBackOnlyItsOwnFields() {
        var queue = TodoQuickQueue()
        queue.append(.urgent(true))
        queue.append(.clearReminder)
        let base = TaskDraft(title: "任务", dueAt: .now, hasExplicitTime: true, remindAt: .now)
        #expect(queue.applying(to: base).isUrgent)
        queue.finish(1)
        let visible = queue.applying(to: base)
        #expect(!visible.isUrgent)
        #expect(visible.remindAt == nil)
        queue.finish(1)
        #expect(queue.applying(to: base) == base)
    }
}
