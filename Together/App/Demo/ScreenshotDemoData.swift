#if TOGETHER_DEMO
import Foundation
import SwiftData
import TogetherCore

/// Real domain records for the dedicated screenshot build only. No production
/// launch argument, setting or remote flag can enable this code.
@MainActor
enum ScreenshotDemoData {
    static let userID = UUID(uuidString: "DE200000-0000-0000-0000-000000000001")!
    static let spaceID = UUID(uuidString: "DE200000-0000-0000-0000-000000000002")!

    static func validateIdentity(bundleIdentifier: String?) throws {
        guard bundleIdentifier == "com.pigdog.Together.demo",
              TogetherBuildIdentity.appGroupIdentifier == "group.com.pigdog.together.demo",
              TogetherBuildIdentity.storeName == "TogetherDemo"
        else {
            throw PersistenceStartupFailure(summary: "Demo identity mismatch; refusing to open storage.")
        }
    }

    /// Seed an empty store atomically. Reopening preserves edits and completion
    /// state; an unexpected existing identity is never overwritten or deleted.
    static func seedIfNeeded(
        in container: ModelContainer,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) throws {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let spaces = try context.fetch(FetchDescriptor<PersistentSpace>())
        if spaces.count == 1, spaces[0].id == spaceID, spaces[0].ownerUserID == userID {
            let profiles = try context.fetch(FetchDescriptor<PersistentUserProfile>())
            guard profiles.count == 1, profiles[0].userID == userID else {
                throw PersistenceStartupFailure(summary: "Demo profile mismatch; existing data preserved.")
            }
            return
        }
        guard spaces.isEmpty,
              try context.fetchCount(FetchDescriptor<PersistentUserProfile>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentItem>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentTaskList>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentProject>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentProjectSubtask>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentTaskSubtask>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentPeriodicTask>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentItemOccurrenceCompletion>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentTaskFollow>()) == 0,
              try context.fetchCount(FetchDescriptor<PersistentTaskLifecycleEvent>()) == 0
        else {
            throw PersistenceStartupFailure(summary: "Demo seed requires an empty store; existing data preserved.")
        }

        let today = calendar.startOfDay(for: referenceDate)
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: today)!
        }
        let start = day(-42)
        let user = User(
            id: userID, displayName: "小一", avatarSystemName: "sun.max.fill",
            createdAt: start, updatedAt: referenceDate,
            preferences: NotificationSettings(
                taskReminderEnabled: false, dailySummaryEnabled: false,
                calendarReminderEnabled: false, completedTaskAutoArchiveEnabled: false
            )
        )
        let profile = PersistentUserProfile(user: user)
        profile.completedTaskAutoArchiveEnabled = false
        context.insert(profile)
        context.insert(PersistentSpace(space: Space(
            id: spaceID, type: .single, displayName: "我的空间", ownerUserID: userID,
            status: .active, createdAt: start, updatedAt: referenceDate
        )))

        let upcoming: [(String, String, Int, [String])] = [
            ("周末采购", "给周末留一点烟火气。按清单买齐，轻松做两顿饭。", 0,
             ["番茄、鸡蛋和生菜", "牛奶和全麦面包", "咖啡豆和水果"]),
            ("读完一章书", "留出半小时，记下一个想继续思考的问题。", 0, []),
            ("准备周五分享", "用三个小例子，讲清楚最近学到的方法。", 0,
             ["整理分享提纲", "挑选三个例子", "试讲并调整时间"]),
            ("傍晚散步二十分钟", "沿河走一走，顺路看看落日。", 0, []),
            ("整理桌面", "把暂时用不到的物品收进抽屉。", -1, []),
            ("安排一次短途假期", "去海边住两晚，把日程留得松一点。", 2,
             ["确定出发日期", "比较交通和住宿", "准备随身行李"]),
            ("给绿植浇水", "先摸摸土壤，干了再浇。", 1, []),
            ("整理旅行照片", "选出十二张喜欢的照片，做一份小相册。", 5, [])
        ]
        for (index, entry) in upcoming.enumerated() {
            let task = makeItem(
                title: entry.0, notes: entry.1, dueAt: day(entry.2),
                createdAt: day(-3), sortOrder: Double(index), completedAt: nil
            )
            context.insert(PersistentItem(item: task))
            insertEvent(.created, item: task, at: task.createdAt, context: context)
            insertEvent(.firstScheduled, item: task, at: task.createdAt.addingTimeInterval(1),
                        newDueAt: task.dueAt, context: context)
            for (subIndex, title) in entry.3.enumerated() {
                context.insert(PersistentTaskSubtask(subtask: TaskSubtask(
                    itemID: task.id, creatorID: userID, title: title,
                    isCompleted: subIndex == 0, sortOrder: subIndex, updatedAt: referenceDate
                )))
            }
        }

        // Populate genuine lifecycle events. Execution Review computes its own
        // rates, trends and completed-task list from these records.
        let historyTitles = [
            "整理本周笔记", "补充冰箱里的水果", "读完一篇长文章", "收拾玄关",
            "完成晨间拉伸", "备好明天的午餐", "整理相册", "寄出一张明信片",
            "清洗咖啡器具", "归还图书", "整理衣柜", "写下本周收获",
            "给阳台绿植换水", "尝试一道新菜", "整理旅行清单", "预约周末球场"
        ]
        for offset in -35...0 {
            if offset % 3 == 0 && offset != 0 { continue }
            for slot in 0..<2 {
                let index = (offset + 35) * 2 + slot
                let completion: Date
                if offset == 0 {
                    completion = max(today, referenceDate.addingTimeInterval(Double(-120 + slot * 30)))
                } else {
                    completion = calendar.date(bySettingHour: 16 + slot, minute: 20, second: 0, of: day(offset))!
                }
                let postponed = index % 5 == 0
                let initialDue = day(offset - (postponed ? 1 : 0))
                let task = makeItem(
                    title: historyTitles[index % historyTitles.count], notes: nil,
                    dueAt: day(offset), createdAt: day(offset - 4),
                    sortOrder: Double(100 + index), completedAt: completion
                )
                context.insert(PersistentItem(item: task))
                insertEvent(.created, item: task, at: task.createdAt, context: context)
                insertEvent(.firstScheduled, item: task, at: task.createdAt.addingTimeInterval(1),
                            newDueAt: initialDue, context: context)
                if postponed {
                    insertEvent(.postponed, item: task, at: day(offset - 2),
                                oldDueAt: initialDue, newDueAt: task.dueAt, context: context)
                }
                insertEvent(.completed, item: task, at: completion, context: context)
            }
        }

        let routines: [(String, PeriodicCycle, PeriodicReminderRule)] = [
            ("阅读二十分钟", .daily, .init(hour: 21, minute: 0)),
            ("睡前整理桌面", .daily, .init(hour: 22, minute: 0)),
            ("周末运动", .weekly, .init(timing: .dayOfPeriod(6), hour: 9, minute: 0)),
            ("给绿植浇水", .weekly, .init(timing: .dayOfPeriod(7), hour: 10, minute: 0)),
            ("整理月度账单", .monthly, .init(timing: .daysBeforeEnd(0), hour: 20, minute: 0)),
            ("备份重要照片", .monthly, .init(timing: .dayOfPeriod(15), hour: 19, minute: 0))
        ]
        for (index, entry) in routines.enumerated() {
            context.insert(PersistentPeriodicTask(task: PeriodicTask(
                spaceID: spaceID, creatorID: userID, title: entry.0,
                cycle: entry.1, reminderRules: [entry.2], sortOrder: Double(index),
                createdAt: start, updatedAt: referenceDate
            )))
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func makeItem(
        title: String, notes: String?, dueAt: Date, createdAt: Date,
        sortOrder: Double, completedAt: Date?
    ) -> Item {
        Item(
            id: UUID(), spaceID: spaceID, creatorID: userID, title: title, notes: notes,
            dueAt: dueAt, status: completedAt == nil ? .inProgress : .completed,
            createdAt: createdAt, updatedAt: completedAt ?? createdAt,
            completedAt: completedAt, completedByUserID: completedAt == nil ? nil : userID,
            sortOrder: sortOrder, isDraft: false
        )
    }

    private static func insertEvent(
        _ kind: TaskLifecycleEventKind, item: Item, at date: Date,
        oldDueAt: Date? = nil, newDueAt: Date? = nil, context: ModelContext
    ) {
        context.insert(PersistentTaskLifecycleEvent(
            taskID: item.id, spaceID: spaceID, kindRawValue: kind.rawValue, occurredAt: date,
            oldDueAt: oldDueAt, newDueAt: newDueAt,
            oldHasExplicitTime: oldDueAt == nil ? nil : false,
            newHasExplicitTime: newDueAt == nil ? nil : false,
            incompleteSubtaskCount: kind == .completed ? 0 : nil
        ))
    }
}
#endif
