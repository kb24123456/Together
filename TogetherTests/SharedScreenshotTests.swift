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
    @Test func peekUsesTheOverlayOriginAcrossScrolledTabContent() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        let overlay = UIView(frame: CGRect(x: 0, y: 116, width: 402, height: 724))
        let tab = UIScrollView(frame: window.bounds)
        tab.contentInsetAdjustmentBehavior = .never
        tab.contentSize = CGSize(width: 402, height: 1400)
        let image = UIView(frame: CGRect(x: 28, y: 414, width: 346, height: 150))
        window.addSubview(tab)
        window.addSubview(overlay)
        tab.addSubview(image)
        tab.contentOffset.y = 200
        let viewport = ScreenshotBackdropSource()
        let thumbnail = ScreenshotBackdropSource()
        viewport.anchor = overlay
        thumbnail.anchor = image

        #expect(viewport.frame(of: thumbnail) == CGRect(x: 28, y: 98, width: 346, height: 150))
        tab.contentOffset.y = 320
        // Keep the full crop for partially visible images.
        #expect(viewport.frame(of: thumbnail) == CGRect(x: 28, y: -22, width: 346, height: 150))
        image.removeFromSuperview()
        #expect(viewport.frame(of: thumbnail) == nil)
    }

    @Test func dragLocksHorizontalPagingAndZoomedReading() {
        for sign: CGFloat in [-1, 1] {
            let diagonal = CGPoint(x: sign * 600, y: -300)
            #expect(ScreenshotViewerLayout.drag(velocity: diagonal, zoom: 1, offset: 0, overflow: 0) == .page)
            #expect(ScreenshotViewerLayout.drag(velocity: diagonal, zoom: 2, offset: 0, overflow: 0) == .read)
            let vertical = CGPoint(x: 150, y: sign * 450)
            #expect(ScreenshotViewerLayout.drag(velocity: vertical, zoom: 1, offset: 0, overflow: 0) == .dismiss)
            #expect(ScreenshotViewerLayout.drag(velocity: vertical, zoom: 1.2, offset: 0, overflow: 0) == .read)
            #expect(!ScreenshotViewerLayout.shouldDismiss(distance: sign * 59, speed: sign * 649))
            #expect(ScreenshotViewerLayout.shouldDismiss(distance: sign * 60, speed: 0))
            #expect(ScreenshotViewerLayout.shouldDismiss(distance: sign * 10, speed: sign * 650))
        }
    }

    @Test func rapidReversalRejectsLateOpeningAndDuplicateCloses() {
        for _ in 0..<100 {
            var transition = ScreenshotTransition()
            let events = [transition.close(), transition.open(), transition.open(),
                          transition.close(), transition.didOpen(), transition.close()]
            #expect(events == [false, true, false, true, false, false])
            #expect(!transition.acceptsInput)
        }
    }

    @Test func settledAndReducedMotionFlowsUseSamePhases() {
        for fade in [false, true] {
            var transition = ScreenshotTransition()
            let open = transition.open()
            #expect(open)
            #expect(ScreenshotTransition.duration(opening: true, fadeOnly: fade) == (fade ? 0.15 : 0.25))
            let didOpen = transition.didOpen()
            #expect(didOpen)
            #expect(transition.acceptsInput)
            let close = transition.close()
            #expect(close)
            #expect(ScreenshotTransition.duration(opening: false, fadeOnly: fade) == (fade ? 0.15 : 0.23))
        }
    }

    @Test func longImageOnlyDismissesOutwardFromAnEdge() {
        func drag(_ y: CGFloat, at offset: CGFloat) -> ScreenshotViewerLayout.Drag {
            ScreenshotViewerLayout.drag(velocity: CGPoint(x: 10, y: y), zoom: 1, offset: offset, overflow: 900)
        }
        #expect(drag(80, at: 0) == .dismiss)
        #expect(drag(-80, at: 0) == .read)
        #expect(drag(80, at: 300) == .read)
        #expect(drag(-80, at: 300) == .read)
        #expect(drag(80, at: 900) == .read)
        #expect(drag(-80, at: 900) == .dismiss)
    }

    @Test func pageWindowDoesNotWrapOrRetainDistantPages() {
        #expect(ScreenshotViewerLayout.neighbors(of: 0, count: 1) == 0...0)
        #expect(ScreenshotViewerLayout.neighbors(of: 0, count: 6) == 0...1)
        #expect(ScreenshotViewerLayout.neighbors(of: 3, count: 6) == 2...4)
        #expect(ScreenshotViewerLayout.neighbors(of: 5, count: 6) == 4...5)
    }

    @Test func flightFillsEachThumbnailWithoutStretching() {
        for source in [CGRect(x: 319, y: 220, width: 56, height: 44), CGRect(x: 16, y: 60, width: 175, height: 320)] {
            for size in [CGSize(width: 354, height: 330), CGSize(width: 64, height: 580),
                         CGSize(width: 350, height: 35)] {
                let rect = ScreenshotViewerLayout.aspectFill(size, in: source)
                #expect(abs(rect.midX - source.midX) < 0.001 && abs(rect.midY - source.midY) < 0.001)
                #expect(abs(rect.width / rect.height - size.width / size.height) < 0.00001)
                #expect(rect.width >= source.width - 0.001 && rect.height >= source.height - 0.001)
                #expect(abs(rect.width - source.width) < 0.001 || abs(rect.height - source.height) < 0.001)
            }
        }
    }

    @Test func normalShotsFitAndLongDocumentsUseReadingWidth() {
        let viewport = CGSize(width: 390, height: 700)
        let wide = ScreenshotViewerLayout.fittedSize(CGSize(width: 900, height: 300), in: viewport)
        #expect(wide == CGSize(width: 390, height: 130))
        let normal = ScreenshotViewerLayout.fittedSize(CGSize(width: 100, height: 215), in: viewport)
        let tall = ScreenshotViewerLayout.fittedSize(CGSize(width: 80, height: 300), in: viewport)
        #expect(abs(normal.height - 700) < 0.001 && abs(normal.width * 2.15 - normal.height) < 0.001)
        #expect(tall.width == 390 && tall.height == 1462.5)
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

    @Test func archivedScreenshotCanReopenAndDeleteOnlyInItsOwnSpace() async throws {
        let schema = Schema(versionedSchema: TogetherSchemaV5.self)
        let store = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let repository = LocalItemRepository(container: store)
        let service = DefaultTaskApplicationService(itemRepository: repository, syncCoordinator: NoOpSyncCoordinator(),
                                                    reminderScheduler: MockReminderScheduler())
        let space = UUID(), actor = UUID(), id = UUID()
        let receipt = SharedScreenshot(id: id, date: .now, fields: ScreenshotFields(),
                                       attachment: ScreenshotImage(image: Data([4, 5]), thumbnail: Data([6])))
        _ = try await service.createTask(id: id, in: space, actorID: actor, draft: receipt.taskDraft())
        let later = Date.now.addingTimeInterval(400 * 86_400)
        for round in 0..<2 {
            _ = try await service.toggleTaskCompletion(in: space, taskID: id, actorID: actor, referenceDate: .now)
            _ = try await repository.archiveCompletedItemsIfNeeded(spaceID: space, referenceDate: later, autoArchiveDays: 30)
            let archived = try await repository.fetchItem(itemID: id)
            #expect(archived?.isArchived == true)
            #expect(try ModelContext(store).fetchCount(FetchDescriptor<PersistentTaskScreenshot>()) == 1)
            if round == 0 {
                await #expect(throws: RepositoryError.self) {
                    try await service.deleteTask(in: UUID(), taskID: id, actorID: actor)
                }
                let restored = try await service.toggleTaskCompletion(in: space, taskID: id, actorID: actor, referenceDate: .now)
                #expect(!restored.isArchived && restored.completedAt == nil && restored.status == .inProgress)
            }
        }
        try await service.deleteTask(in: space, taskID: id, actorID: actor)
        #expect(try ModelContext(store).fetchCount(FetchDescriptor<PersistentTaskScreenshot>()) == 0)
        let deleted = try await repository.fetchItem(itemID: id)
        #expect(deleted == nil)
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
