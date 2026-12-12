import Foundation
import Testing
@testable import Together

struct OCRScreenshotDraftParserTests {
    private let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600) ?? .gmt
        return calendar
    }()

    @Test func resolvesUpcomingSundayWithoutAnInventedTimeOrReminder() throws {
        let source = "周日记得送狗去洗澡"
        let task = try #require(parse(source, date: "周日").first)

        #expect(task.title == "送狗洗澡")
        #expect(task.dueAt == date(2026, 11, 29))
        #expect(!task.hasExplicitTime)
        #expect(task.remindAt == nil)
    }

    @Test func resolvesAWeekdayFromTheAssociatedMessageDateAndPreservesClockTime() throws {
        let source = "下周日下午3点半送狗去洗澡"
        let task = try #require(parse(source, date: "下周日", time: "下午3点半", messageDate: "2026年11月14日").first)

        #expect(task.dueAt == date(2026, 11, 22, hour: 15, minute: 30))
        #expect(task.hasExplicitTime)
    }

    @Test func rejectsShortenedWeekAndTimePhrases() throws {
        let source = "下周日下午3点送狗去洗澡"
        let dateMissing = try #require(parse(source, date: "周日").first)
        let timeMissing = try #require(parse(source, date: "下周日", time: "3点").first)

        #expect(dateMissing.dueAt == nil)
        #expect(timeMissing.dueAt == date(2026, 12, 6))
        #expect(!timeMissing.hasExplicitTime)
    }

    @Test func readsAnExplicitDateBesideAClockTime() throws {
        let source = "2026-11-29 下午 3:20 送狗去洗澡"
        let task = try #require(parse(source, date: "2026-11-29", time: "下午 3:20").first)

        #expect(task.dueAt == date(2026, 11, 29, hour: 15, minute: 20))
        #expect(task.hasExplicitTime)
    }

    @Test func rejectsUnclearAnchorsButKeepsExplicitCalendarDates() throws {
        let unknownRelativeDay = try #require(parse("明天送狗去洗澡", date: "明天", messageDate: "上周六").first)
        let explicitDay = try #require(parse("12月3日送狗去洗澡", date: "12月3日").first)
        let invalidDay = try #require(parse("2026年2月30日送狗去洗澡", date: "2026年2月30日").first)

        #expect(unknownRelativeDay.dueAt == nil)
        #expect(explicitDay.dueAt == date(2026, 12, 3))
        #expect(invalidDay.dueAt == nil)
    }

    @Test func rejectsMissingEvidenceAndDeduplicatesRepeatedCandidates() throws {
        let valid = OCRScreenshotTaskCandidate(
            title: "送狗洗澡", sourceText: "送狗去洗澡", dateText: nil, timeText: nil, messageDateText: nil
        )
        let invented = OCRScreenshotTaskCandidate(
            title: "买药", sourceText: "记得买药", dateText: nil, timeText: nil, messageDateText: nil
        )
        let tasks = OCRScreenshotDraftParser.tasks(
            from: [valid, invented, valid], rawText: "送狗去\n洗澡",
            referenceDate: try #require(date(2026, 11, 28)), calendar: calendar
        )

        #expect(tasks.map(\.title) == ["送狗洗澡"])
    }

    @Test func fallbackSuggestsOnlyExplicitActionsAndUsesChatDateForDayOfMonth() throws {
        let text = """
        07:01
        联系人
        某地美食求助
        请推荐美食
        2025年9月10日 15:56
        15号一早送小狗去宠物店寄养
        嗯嗯
        """
        let tasks = OCRScreenshotDraftParser.fallbackTasks(
            rawText: text, referenceDate: try #require(date(2026, 11, 28)), calendar: calendar
        )

        #expect(tasks.map(\.title) == ["送小狗去宠物店寄养"])
        let task = try #require(tasks.first)
        #expect(task.dueAt == date(2025, 9, 15))
        #expect(task.notes == "一早")
        #expect(!task.hasExplicitTime)
        #expect(!task.isSelected)
    }

    @Test func fallbackRejectsChatterAndDoesNotInventAMonthForDayOfMonth() throws {
        let text = """
        早上好
        07:01
        明天天气还不错
        明天还不错
        明天不用送小狗
        17号已经买过纸巾
        19号取快递吗？
        15号一早送小狗去寄养
        """
        let tasks = OCRScreenshotDraftParser.fallbackTasks(
            rawText: text, referenceDate: try #require(date(2026, 11, 28)), calendar: calendar
        )

        #expect(tasks.map(\.title) == ["送小狗去寄养"])
        #expect(tasks.first?.dueAt == nil)
    }

    private func parse(_ source: String, date dueDate: String?, time: String? = nil, messageDate: String? = nil) throws -> [OCRImportTaskDraft] {
        try OCRScreenshotDraftParser.tasks(
            from: [OCRScreenshotTaskCandidate(
                title: "送狗洗澡", sourceText: source, dateText: dueDate, timeText: time, messageDateText: messageDate
            )],
            rawText: [messageDate, source].compactMap { $0 }.joined(separator: "\n"),
            referenceDate: #require(date(2026, 11, 28)), calendar: calendar
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
    }
}
