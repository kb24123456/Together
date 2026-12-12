import AppIntents
import Foundation
import SwiftData
import Testing
import TogetherCore
import UIKit
import UniformTypeIdentifiers
@testable import Together

@MainActor
struct SharedScreenshotTests {
    @Test func peekDismissalUsesDistanceOrSpeedInAnyDirection() {
        for direction in [CGSize(width: 1, height: 0), CGSize(width: -1, height: 0),
                          CGSize(width: 0, height: 1), CGSize(width: 0, height: -1),
                          CGSize(width: -0.6, height: 0.8), CGSize(width: 0.8, height: -0.6)] {
            func offset(_ distance: CGFloat) -> CGSize {
                CGSize(width: direction.width * distance, height: direction.height * distance)
            }
            #expect(!ScreenshotViewerLayout.shouldDismiss(offset(59), velocity: offset(649)))
            #expect(ScreenshotViewerLayout.shouldDismiss(offset(60), velocity: .zero))
            #expect(ScreenshotViewerLayout.shouldDismiss(offset(14), velocity: offset(650)))
        }
    }

    @Test func peekDragShrinksWithDiminishingReturnsInAnyDirection() {
        let target = CGRect(x: 24, y: 110, width: 350, height: 420)
        #expect(ScreenshotViewerLayout.dragged(target, translation: .zero) == target)
        var previous: CGFloat = 1
        var previousDrop: CGFloat = 1
        for distance in stride(from: CGFloat(20), through: 200, by: 20) {
            let translation = CGSize(width: -0.6 * distance, height: 0.8 * distance)
            let rect = ScreenshotViewerLayout.dragged(target, translation: translation)
            let scale = rect.width / target.width
            #expect(abs(rect.midX - target.midX - translation.width) < 0.001)
            #expect(abs(rect.midY - target.midY - translation.height) < 0.001)
            #expect(abs(scale - rect.height / target.height) < 0.001)
            #expect(scale >= 0.78 && scale < previous)
            #expect(previous - scale < previousDrop)
            if distance == 60 { #expect(abs(scale - 0.87) < 0.01) }
            if distance == 180 { #expect(abs(scale - 0.78) < 0.01) }
            previousDrop = previous - scale
            previous = scale
        }
    }

    @Test func screenshotCornersAdaptToVeryNarrowCrops() {
        #expect(ScreenshotViewerLayout.cornerRadius(for: CGSize(width: 330, height: 610)) == 40)
        #expect(ScreenshotViewerLayout.cornerRadius(for: CGSize(width: 330, height: 45)) == 9)
        #expect(ScreenshotViewerLayout.cornerRadius(for: CGSize(width: 60, height: 600)) == 12)
    }

    @Test func peekUsesAnAspectFillCropAtSourceAndTheWholeImageAtRest() {
        let source = CGRect(x: 319, y: 220, width: 56, height: 44)
        for size in [CGSize(width: 354, height: 330), CGSize(width: 64, height: 580),
                     CGSize(width: 350, height: 35)] {
            let target = CGRect(origin: CGPoint(x: 24, y: 100), size: size)
            for rect in [source, target, ScreenshotViewerLayout.dragged(target, translation: CGSize(width: -45, height: 70))] {
                let transform = ScreenshotViewerLayout.transform(from: target, to: rect)
                #expect(abs(transform.offset.width + target.midX - rect.midX) < 0.001)
                #expect(abs(transform.offset.height + target.midY - rect.midY) < 0.001)
                #expect(abs(transform.crop.width * transform.scale - rect.width) < 0.001)
                #expect(abs(transform.crop.height * transform.scale - rect.height) < 0.001)
                #expect(transform.crop.width <= size.width + 0.001 && transform.crop.height <= size.height + 0.001)
                if rect == target { #expect(transform.scale == 1 && transform.crop == size) }
            }
        }
    }

    @Test func peekPreservesMarginsAspectAndRoomForSurroundingTasks() {
        let phone = CGSize(width: 402, height: 778)
        let wide = ScreenshotViewerLayout.fittedSize(CGSize(width: 900, height: 300), in: phone)
        #expect(wide == CGSize(width: 354, height: 118))
        for viewport in [phone, CGSize(width: 700, height: 380), CGSize(width: 330, height: 342)] {
            for size in [CGSize(width: 1206, height: 2622), CGSize(width: 400, height: 3600),
                         CGSize(width: 400, height: 400), CGSize(width: 2400, height: 1200)] {
                let fit = ScreenshotViewerLayout.fittedSize(size, in: viewport)
                #expect(fit.width <= viewport.width - 48 + 0.001)
                #expect(fit.height <= viewport.height * 0.88 + 0.001)
                #expect((viewport.width - fit.width) / 2 >= 71.99 || (viewport.height - fit.height) / 2 >= 71.99)
                #expect(abs(fit.width / fit.height - size.width / size.height) < 0.00001)
            }
        }
    }

    @Test func extraTallShotsUseMoreSpaceAndEmptyLayoutsDoNotStartDecoding() {
        let viewport = CGSize(width: 390, height: 700)
        let normal = ScreenshotViewerLayout.fittedSize(CGSize(width: 100, height: 215), in: viewport)
        let tall = ScreenshotViewerLayout.fittedSize(CGSize(width: 80, height: 300), in: viewport)
        #expect(abs(normal.height - 490) < 0.001)
        #expect(abs(tall.height - 616) < 0.001)
        #expect(ScreenshotViewerLayout.fittedSize(.zero, in: viewport) == .zero)
        #expect(ScreenshotViewerLayout.fittedSize(viewport, in: .zero) == .zero)
    }

    @Test func cropCornersEdgesAndInteriorUseIndependentAxes() {
        let initial = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let delta = CGSize(width: 0.125, height: -0.125)
        let expected: [(ScreenshotCrop, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (.topLeft, 3, 1, 6, 6), (.top, 2, 1, 6, 6), (.topRight, 2, 1, 7, 6),
            (.right, 2, 2, 7, 6), (.bottomRight, 2, 2, 7, 5), (.bottom, 2, 2, 6, 5),
            (.bottomLeft, 3, 2, 6, 5), (.left, 3, 2, 6, 6), (.move, 3, 1, 7, 5)
        ]
        for (target, x, y, right, bottom) in expected {
            let result = target.applying(delta, to: initial)
            #expect(result == CGRect(x: x / 8, y: y / 8, width: (right - x) / 8, height: (bottom - y) / 8))
            for width in [12.0, 220.0] {
                let rect = CGRect(x: 20, y: 30, width: width, height: 300)
                #expect(ScreenshotCrop.target(at: target.point(in: rect), in: rect) == target)
            }
        }
    }

    @Test func cropStaysInBoundsAndEdgesWorkAwayFromMidpoints() {
        let frame = CGRect(x: 100, y: 100, width: 200, height: 400)
        #expect(ScreenshotCrop.target(at: CGPoint(x: 85, y: 153), in: frame) == .left)
        #expect(ScreenshotCrop.target(at: CGPoint(x: 250, y: 518), in: frame) == .bottom)
        #expect(ScreenshotCrop.target(at: .zero, in: frame) == nil)
        let delta = CGSize(width: -2, height: 2)
        let initial = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let moved = ScreenshotCrop.move.applying(delta, to: initial)
        #expect(moved == CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5))
        let small = ScreenshotCrop.topRight.applying(delta, to: initial)
        #expect(abs(small.width - 0.04) < 0.00001 && abs(small.height - 0.04) < 0.00001)
        #expect(ScreenshotCrop.bottomLeft.applying(delta, to: initial).maxY == 1)
    }

    @Test func screenshotEditsSurviveRecroppingAndStaleSuggestions() {
        var draft = ScreenshotCaptureDraft()
        let time = Date(timeIntervalSince1970: 12300)
        let original = ScreenshotFields(title: "旧标题", notes: "旧备注", time: .now)
        draft.accept(original, for: ScreenshotCrop.full)
        #expect(draft.fields == original)
        draft.editedTitle = "手动标题"
        draft.editedTime = time
        let region = CGRect(x: 0, y: 0, width: 1, height: 0.5)
        draft.select(region)
        draft.accept(original, for: ScreenshotCrop.full)
        #expect(draft.suggestion == nil && draft.fields.notes == nil)
        draft.accept(ScreenshotFields(title: "新标题", notes: "新备注"), for: region)
        #expect(draft.fields == ScreenshotFields(title: "手动标题", notes: "新备注", time: time))
        draft.select(ScreenshotCrop.full)
        #expect(draft.fields == ScreenshotFields(title: "手动标题", time: time))
    }

    @Test func captureUsesSelectedClockOnSaveDayWithoutReminder() {
        let now = Date.now
        let time = Date(timeIntervalSince1970: 12300)
        let receipt = SharedScreenshot(id: UUID(), date: now, fields: ScreenshotFields(title: "取件", time: time),
                                       attachment: ScreenshotImage(image: Data([1]), thumbnail: Data([2])))
        let task = receipt.taskDraft()
        #expect(task.hasExplicitTime && task.remindAt == nil)
        #expect(task.dueAt.map { Calendar.current.isDate($0, inSameDayAs: now) } == true)
        #expect(task.dueAt.map { Calendar.current.dateComponents([.hour, .minute], from: $0) }
                == Calendar.current.dateComponents([.hour, .minute], from: time))
        #expect(task.screenshot == receipt.attachment)
    }

    @Test func preservesLeadingZerosAndIgnoresReceiptAdvertising() throws {
        let suggestion = try #require(ScreenshotFields.localSuggestion(
            text: "到站包裹\n3号柜001234\n今日入站\n去下单", today: .now, calendar: .current))
        #expect(suggestion.title == "取快递")
        #expect(suggestion.notes == "3号柜 · 取件码 001234")
        #expect(suggestion.time == nil)
    }

    @Test func dinnerKeepsOnlyAnExplicitClock() {
        func fields(_ text: String) -> ScreenshotFields? {
            ScreenshotFields.localSuggestion(text: text, today: .now, calendar: .current)
        }
        #expect(fields("今晚19:00在观音桥吃饭")?.time.map { Calendar.current.component(.hour, from: $0) } == 19)
        #expect(fields("晚上吃饭")?.time == nil)
        #expect(fields("今晚不去吃饭了") == nil)
    }

    @Test func screenshotSelectionRoundsInwardAndClipsToImage() {
        #expect(ScreenshotCapture.pixelBounds(
            for: CGRect(x: -0.1, y: 0.123, width: 0.537, height: 1), width: 100, height: 200
        ) == CGRect(x: 0, y: 25, width: 43, height: 175))
        #expect(ScreenshotCapture.pixelBounds(
            for: CGRect(x: 0.11, y: 0.11, width: 0.01, height: 0.01), width: 10, height: 10
        ) == nil)
    }

    @Test func screenshotAttachmentEncodesOnlySelectedPixels() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = try #require(UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600), format: format)
            .image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 400, height: 600))
            }.pngData())
        let capture = try await ScreenshotCapture.read(IntentFile(data: data, filename: "capture.png", type: .png))
        let cropped = try #require(capture.cropped(to: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)))
        let attachment = try await ScreenshotCapture.attachment(from: cropped)
        let image = try #require(UIImage(data: attachment.image)?.cgImage)
        let thumbnail = try #require(UIImage(data: attachment.thumbnail)?.cgImage)
        #expect(image.width == 200 && image.height == 300)
        #expect(thumbnail.width == 160 && thumbnail.height == 240)
    }

    @Test func peekLoadsOnlyTheRequestedTasksImage() async throws {
        let schema = Schema([PersistentTaskScreenshot.self])
        let store = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(store)
        let selectedID = UUID()
        for (id, size) in [(UUID(), CGSize(width: 100, height: 300)), (selectedID, CGSize(width: 300, height: 100))] {
            let data = UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.9) { renderer in
                UIColor.blue.setFill()
                renderer.fill(CGRect(origin: .zero, size: size))
            }
            context.insert(PersistentTaskScreenshot(taskID: id, attachment: ScreenshotImage(image: data, thumbnail: Data())))
        }
        try context.save()
        let target = CGSize(width: 150, height: 50)
        let preview = await ScreenshotPeek.loadImage(taskID: selectedID, container: store, size: target)
        let image = try #require(preview?.cgImage)
        #expect(image.width > image.height && image.width <= 150)
        let missing = await ScreenshotPeek.loadImage(taskID: UUID(), container: store, size: target)
        #expect(missing == nil)
    }

    @Test func screenshotReaderAcceptsFileBackedImages() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 96, height: 144)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        let data = try #require(image.jpegData(compressionQuality: 0.9))
        let url = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        try data.write(to: url, options: .atomic)

        let capture = try await ScreenshotCapture.read(IntentFile(fileURL: url, type: .jpeg))
        #expect(capture.image.width == 96 && capture.image.height == 144)
    }

    @Test func imageOnlyReceiptSurvivesReplayAndIsDeletedWithTask() async throws {
        let schema = Schema(versionedSchema: TogetherSchemaV5.self)
        let store = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let repository = LocalItemRepository(container: store)
        let service = DefaultTaskApplicationService(itemRepository: repository, syncCoordinator: NoOpSyncCoordinator(),
                                                    reminderScheduler: MockReminderScheduler())
        let space = UUID(), actorID = UUID()
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: .now))
        let receipt = SharedScreenshot(id: UUID(), date: yesterday, fields: ScreenshotFields(),
                                       attachment: ScreenshotImage(image: Data([4, 5]), thumbnail: Data([6])))
        let draft = receipt.taskDraft()
        for _ in 0..<2 {
            _ = try await service.createTask(id: receipt.id, in: space, actorID: actorID, draft: draft)
        }

        let context = ModelContext(store)
        let tasks = try context.fetch(FetchDescriptor<PersistentItem>())
        #expect(tasks.count == 1 && tasks.first?.dueAt == Calendar.current.startOfDay(for: yesterday))
        let images = try context.fetch(FetchDescriptor<PersistentTaskScreenshot>())
        #expect(images.count == 1 && images.first?.image == receipt.attachment.image)
        try await repository.deleteItem(itemID: receipt.id)
        #expect(try ModelContext(store).fetchCount(FetchDescriptor<PersistentTaskScreenshot>()) == 0)
    }
}
