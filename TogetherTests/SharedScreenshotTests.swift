import AppIntents
import Foundation
import SwiftData
import SwiftUI
import Testing
import TogetherCore
import UIKit
import UniformTypeIdentifiers
@testable import Together

@MainActor
struct SharedScreenshotTests {
    @Test func galleryPreviewRequiresMatchingTaskSizeAndThumbnail() throws {
        let registry = ScreenshotTileRegistry()
        let id = UUID()
        let pixels = CGSize(width: 120, height: 180)
        let image = UIGraphicsImageRenderer(size: pixels).image { _ in }
        let data = try #require(image.pngData())
        let edge = ScreenshotEdge(light: 1, dark: 0)
        registry.storePreview(image, for: id, pixels: pixels, thumbnail: data, edge: edge)
        #expect(registry.edge(for: id) == edge)
        #expect(registry.preview(for: id, pixels: pixels, thumbnail: data) === image)
        #expect(registry.preview(for: UUID(), pixels: pixels, thumbnail: data) == nil)
        #expect(registry.preview(for: id, pixels: .zero, thumbnail: data) == nil)
        #expect(registry.preview(for: id, pixels: pixels, thumbnail: Data()) == nil)
    }

    @Test func thumbnailCacheReusesImagesAndDistinguishesReplacements() async throws {
        let cache = ScreenshotThumbnailCache()
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 56, height: 44))
        let red = try #require(renderer.image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 56, height: 44))
        }.pngData())
        let blue = try #require(renderer.image { ctx in
            UIColor.blue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 56, height: 44))
        }.pngData())
        await cache.prepare(red)
        let first = try #require(cache.thumbnail(red))
        #expect(first.size == UIImage(data: red)?.size)
        #expect(cache.thumbnail(Data([UInt8](red))) === first)
        let replacement = try #require(cache.thumbnail(blue))
        #expect(replacement !== first)
        await cache.prepare(blue)
        #expect(cache.thumbnail(blue) === replacement)
        #expect(cache.thumbnail(Data()) == nil)
    }

    @Test func galleryCachesOnlyLiveTasksDimensionsAndEdgeMeasurements() throws {
        let entry = GalleryTask(task: Item(id: UUID(), creatorID: UUID(), title: "截图", status: .inProgress,
                                           createdAt: .now, updatedAt: .now, isDraft: false))
        let registry = ScreenshotTileRegistry()
        registry.update([entry])
        let pixels = CGSize(width: 120, height: 60)
        let image = UIGraphicsImageRenderer(size: pixels).image { _ in }
        let data = try #require(image.pngData())
        var reads = 0
        func thumbnail() -> Data {
            reads += 1
            return data
        }
        #expect(registry.aspect(for: entry.id, thumbnail: nil) == 1)
        #expect(registry.aspect(for: entry.id, thumbnail: thumbnail()) == 2)
        #expect(registry.aspect(for: entry.id, thumbnail: thumbnail()) == 2)
        #expect(reads == 1)
        registry.storePreview(image, for: entry.id, pixels: pixels, thumbnail: data, edge: ScreenshotEdge(light: 1))
        registry.update([])
        #expect(registry.preview(for: entry.id, pixels: pixels, thumbnail: data) == nil)
        #expect(registry.edge(for: entry.id) == nil)
        #expect(registry.aspect(for: entry.id, thumbnail: nil) == 1)
    }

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

    @Test func previewUsesSeparateMaskedStrengthsAndReusesThemOnRefocus() throws {
        let viewport = CGRect(x: 0, y: 0, width: 402, height: 874)
        let card = CGRect(x: 12, y: 367, width: 378, height: 140)
        let stage = UIView(frame: viewport)
        let blur = ScreenshotPeekBackdrop()
        stage.addSubview(blur)
        blur.prepare(in: viewport, picture: card, reduceTransparency: false, clearAbove: 111)
        defer { blur.stop() }
        blur.activate(expanding: true)
        #expect(blur.transform.a < 0.01)
        blur.reveal()
        let fields = blur.subviews.compactMap { $0 as? UIVisualEffectView }
        #expect(fields.count == ScreenshotViewerLayout.blurBands.count)
        #expect(blur.usesMaterial && blur.alpha == 1 && blur.mask == nil && blur.transform == .identity)
        for (field, band) in zip(fields, ScreenshotViewerLayout.blurBands) {
            let image = try #require((field.mask as? UIImageView)?.image)
            #expect(image.capInsets.top == band.feather && image.capInsets.left == band.feather)
            #expect(field.effect is UIBlurEffect && field.alpha == 1)
            #expect(blur.convert(field.frame, to: stage).contains(card))
            #expect(field.frame.height == card.height + 2 * band.reach)
        }
        let portrait = CGRect(x: 60, y: 134, width: 282, height: 536)
        blur.fitMasks(to: portrait)
        blur.focus(on: portrait)
        #expect(blur.subviews.elementsEqual(fields, by: { $0 === $1 }))
        for field in fields {
            #expect(abs(blur.convert(field.frame, to: stage).minY - 111) < 0.01)
            #expect(field.transform == .identity)
            let image = try #require((field.mask as? UIImageView)?.image)
            #expect(image.capInsets.top <= 23)
        }
    }

    @Test func motionlessPreviewRetainsItsPositionOnAnInterruptedFade() {
        let viewport = CGRect(x: 0, y: 0, width: 402, height: 874)
        let card = CGRect(x: 12, y: 130, width: 378, height: 327)
        let blur = ScreenshotPeekBackdrop()
        blur.prepare(in: viewport, picture: card, reduceTransparency: false)
        blur.activate(expanding: false)
        let center = blur.center
        #expect(blur.transform == .identity)
        blur.reveal()
        blur.fadeOut(duration: ScreenshotTransition.duration(opening: false, fadeOnly: true))
        blur.stop()
        blur.stop()
        #expect(blur.center == center && blur.transform == .identity)
    }

    @Test func previewSkipsAllMaterialsWhenTransparencyIsReduced() {
        let viewport = CGRect(x: 0, y: 0, width: 402, height: 874)
        let card = CGRect(x: 12, y: 367, width: 378, height: 140)
        let opaque = ScreenshotPeekBackdrop()
        opaque.prepare(in: viewport, picture: card, reduceTransparency: true)
        opaque.activate(expanding: true)
        opaque.focus(on: card)
        opaque.reveal()
        #expect(!opaque.usesMaterial && opaque.subviews.isEmpty && opaque.transform == .identity)
        #expect(opaque.frame == viewport && opaque.backgroundColor == .systemBackground)
        opaque.prepare(in: viewport, picture: card, reduceTransparency: true, clearAbove: 111)
        #expect(opaque.frame.minY == 111 && opaque.frame.maxY == viewport.maxY)
    }

    @Test func peekFindsTheCurrentRowAfterReflowWithoutChangingPageOrder() throws {
        let entries = (0..<4).map { _ in
            GalleryTask(task: Item(id: UUID(), creatorID: UUID(), title: "截图", status: .inProgress,
                                   createdAt: .now, updatedAt: .now, isDraft: false))
        }
        let day = ScreenshotCanvas.Day(items: entries.map { ($0.id, 1) })
        let registry = ScreenshotTileRegistry()
        registry.update(entries)
        registry.rows = ScreenshotCanvas.rows(days: [day], width: 346, minimum: 140)
        var anchor: UUID?
        let gallery = ScreenshotGalleryPages(
            content: GalleryContent(tasks: entries, calendar: .current, scope: .pending),
            registry: registry, calendar: .current,
            reveal: { anchor = registry.rowID(containing: $0) }
        )
        let peek = try #require(ScreenshotPeek(taskID: entries[0].id, source: ScreenshotBackdropSource(),
                                               radius: ScreenshotCanvas.radius, thumbnail: UIImage(), gallery: gallery))
        peek.settle(at: 1)
        #expect(anchor == entries[0].id)
        registry.rows = ScreenshotCanvas.rows(days: [day], width: 264, minimum: 140)
        gallery.reveal(peek.currentID)
        #expect(anchor == entries[1].id)
        peek.settle(at: 3)
        #expect(anchor == entries[3].id)
        #expect(peek.ids == entries.map(\.id))
    }

    @Test func galleryPositionAndTaskIdentityStayTogether() throws {
        let ids = [UUID(), UUID(), UUID()]
        let entries = ids.map { id in
            GalleryTask(task: Item(id: id, creatorID: UUID(), title: "截图", status: .inProgress,
                                   createdAt: .now, updatedAt: .now, isDraft: false))
        }
        var revealed: [UUID] = []
        let gallery = ScreenshotGalleryPages(
            content: GalleryContent(tasks: entries, calendar: .current, scope: .pending),
            registry: ScreenshotTileRegistry(), calendar: .current,
            reveal: { revealed.append($0) }
        )
        func peek(_ id: UUID) -> ScreenshotPeek? {
            ScreenshotPeek(taskID: id, source: ScreenshotBackdropSource(), radius: 18, thumbnail: UIImage(), gallery: gallery)
        }
        #expect(peek(UUID()) == nil)
        let selection = try #require(peek(ids[1]))
        #expect(selection.currentIndex == 1 && selection.currentID == ids[1])
        let identity = selection.id
        #expect(selection.currentSource === selection.source)
        #expect(selection.radius(for: CGSize(width: 100, height: 42)) == 7)
        gallery.registry.update(entries)
        selection.settle(at: 1)
        #expect(revealed.isEmpty)
        selection.settle(at: 2)
        selection.settle(at: -1)
        selection.settle(at: ids.count)
        #expect(selection.id == identity)
        #expect(revealed == [ids[2]])
        #expect(selection.entry == entries[2])
        #expect(selection.currentSource == nil)
        let replacement = ScreenshotBackdropSource()
        gallery.registry.visibleTiles[ids[1]] = (replacement, selection.thumbnail)
        selection.settle(at: 1)
        #expect(revealed == [ids[2]])
        #expect(selection.currentSource === replacement)
        gallery.registry.update(Array(entries.prefix(2)))
        #expect(selection.entry == entries[1])
        selection.settle(at: 2)
        #expect(selection.entry == nil)
        #expect(revealed == [ids[2]])
        #expect(selection.currentID == ids[2] && selection.initialIndex == 1)
    }

    @Test func scopeIndicatorMovesAndResizesThroughIntermediateFrames() {
        let bounds = CGRect(x: 0, y: 0, width: 226, height: 60)
        let first = CGRect(x: 0, y: 8, width: 96, height: 44)
        let last = CGRect(x: 100, y: 0, width: 126, height: 60)
        var shape = ScreenshotScopeIndicator(pending: first, completed: last, animatableData: 0)
        #expect(shape.path(in: bounds).boundingRect == first)
        shape.animatableData = 0.5
        #expect(shape.path(in: bounds).boundingRect == CGRect(x: 50, y: 4, width: 111, height: 52))
        shape.animatableData = 1
        #expect(shape.path(in: bounds).boundingRect == last)
        shape.animatableData = 0.25
        #expect(shape.path(in: bounds).boundingRect == CGRect(x: 25, y: 6, width: 103.5, height: 48))
    }

    @Test func galleryHoldsOnlyTappedCardsUntilTheirOwnFeedbackFinishes() {
        func pending() -> GalleryTask {
            GalleryTask(task: Item(id: UUID(), creatorID: UUID(), title: "截图", status: .inProgress,
                                   createdAt: .now, updatedAt: .now, isDraft: false))
        }
        let first = pending(), second = pending(), deleted = pending(), other = pending()
        let saved = [first, second, other].map { entry in
            var item = entry.task
            item.status = .completed
            return GalleryTask(task: item)
        }
        var holding = [first.id: first, second.id: second, deleted.id: deleted]
        func gallery(_ scope: GalleryContent.Scope) -> GalleryContent {
            GalleryContent(tasks: GalleryContent.displaying(saved, holding: holding), calendar: .current, scope: scope)
        }
        #expect(gallery(.pending).pageIDs == [first.id, second.id])
        #expect(gallery(.completed).pageIDs == [other.id])
        holding[first.id] = nil
        #expect(gallery(.pending).pageIDs == [second.id])
        #expect(gallery(.pending).completedCount == 2)
        holding.removeAll()
        #expect(gallery(.completed).tasks == saved)
        #expect(GalleryContent.displaying([first], holding: holding) == [first])
    }

    @Test func galleryCountsStayInSyncAcrossRapidScopeChanges() {
        var item = Item(id: UUID(), creatorID: UUID(), title: "截图", status: .inProgress,
                        createdAt: .now, updatedAt: .now, isDraft: false)
        for status in [ItemStatus.inProgress, .completed, .inProgress] {
            item.status = status
            for scope in [GalleryContent.Scope.pending, .completed, .pending, .completed] {
                let result = GalleryContent(tasks: [GalleryTask(task: item)], calendar: .current, scope: scope)
                #expect(result.pendingCount == (status == .inProgress ? 1 : 0))
                #expect(result.completedCount == (status == .completed ? 1 : 0))
                let isVisible = (status == .completed) == (scope == .completed)
                #expect(result.pageIDs == (isVisible ? [item.id] : []))
            }
        }
        for scope in [GalleryContent.Scope.pending, .completed] {
            let empty = GalleryContent(tasks: [], calendar: .current, scope: scope)
            #expect(empty.pendingCount == 0 && empty.completedCount == 0 && empty.days.isEmpty)
        }
    }

    @Test func gallerySeparatesHistoryAndPagesInVisibleDayOrder() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        func entry(_ seconds: TimeInterval, done: Bool = false, archived: Bool = false) -> GalleryTask {
            let added = Date(timeIntervalSinceReferenceDate: seconds)
            return GalleryTask(task: Item(id: UUID(), creatorID: UUID(), title: "截图", dueAt: .distantFuture,
                                          status: done ? .completed : .inProgress, createdAt: added, updatedAt: added,
                                          completedAt: archived ? added : nil, isDraft: false, isArchived: archived))
        }
        let latest = entry(90_000), done = entry(89_000, done: true), other = entry(88_000)
        let archived = entry(200, archived: true), older = entry(100)
        let tasks = [latest, done, other, archived, older]
        let pending = GalleryContent(tasks: tasks, calendar: calendar, scope: .pending)
        #expect(pending.tasks.count == 3 && pending.completedCount == 2)
        #expect(pending.days.map(\.tasks) == [[latest, other], [older]])
        #expect(pending.pageIDs == [latest.id, other.id, older.id])
        let history = GalleryContent(tasks: tasks, calendar: calendar, scope: .completed)
        #expect(history.days.map(\.tasks) == [[done], [archived]])
        #expect(history.pageIDs == [done.id, archived.id])
        #expect(history.tasks.count == pending.completedCount)
        #expect(history.pendingCount == 3 && history.completedCount == 2)
        #expect(Set(history.pageIDs).isDisjoint(with: pending.pageIDs))
    }

    @Test func galleryDistinguishesEmptyFinishedAndRestoredTasks() {
        func gallery(_ tasks: [GalleryTask], _ scope: GalleryContent.Scope = .pending) -> GalleryContent {
            GalleryContent(tasks: tasks, calendar: .current, scope: scope)
        }
        let empty = gallery([])
        #expect(empty.tasks.isEmpty && empty.completedCount == 0)
        var task = Item(id: UUID(), creatorID: UUID(), title: "截图", status: .inProgress,
                        createdAt: .now, updatedAt: .now, isDraft: false)
        let opened = gallery([GalleryTask(task: task)])
        task.status = .completed
        let finished = gallery([GalleryTask(task: task)])
        #expect(opened.pageIDs == [task.id])
        #expect(finished.pageIDs.isEmpty && finished.days.isEmpty && finished.completedCount == 1)
        #expect(gallery([GalleryTask(task: task)], .completed).pageIDs == [task.id])
        task.status = .inProgress
        let restored = gallery([GalleryTask(task: task)])
        #expect(restored.pageIDs == [task.id] && restored.completedCount == 0)
        #expect(gallery([GalleryTask(task: task)], .completed).pageIDs.isEmpty)
    }

    @Test func largeHistoryDoesNotAddDaysOrPagesToPendingGallery() {
        let tasks = (0..<1000).map { index in
            let date = Date(timeIntervalSinceReferenceDate: -Double(index) * 86400)
            return GalleryTask(task: Item(id: UUID(), creatorID: UUID(), title: "截图",
                                          status: index == 42 ? .inProgress : .completed,
                                          createdAt: date, updatedAt: date, isDraft: false))
        }
        let pending = GalleryContent(tasks: tasks, calendar: .current, scope: .pending)
        #expect(pending.days.count == 1)
        #expect(pending.pageIDs == [tasks[42].id])
        #expect(pending.completedCount == 999)
        let history = GalleryContent(tasks: tasks, calendar: .current, scope: .completed)
        #expect(history.pendingCount == 1 && history.completedCount == 999)
        #expect(history.pageIDs.count == 999)
        #expect(history.pageIDs.first == tasks.first?.id && history.pageIDs.last == tasks.last?.id)
    }

    @Test func screenshotHeadingUsesLocalAdditionDayAndMinuteAcrossYearBoundary() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        let now = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 0, minute: 5)))
        let today = ScreenshotHeading(added: now, now: now, calendar: calendar)
        #expect(today.title == "今天" && today.subtitle == "00:05 加入")
        let yesterday = ScreenshotHeading(added: now.addingTimeInterval(-600), now: now, calendar: calendar)
        #expect(yesterday.title == "昨天" && yesterday.subtitle == "23:55 加入")
        let older = ScreenshotHeading(added: now.addingTimeInterval(-172800), now: now, calendar: calendar)
        #expect(older.title == "2026年12月30日" && older.subtitle == "星期三 · 00:05 加入")
    }

    @Test func galleryShowsPositionOnlyForMultipleImages() {
        let now = Date()
        let heading = ScreenshotHeading(added: now, now: now, calendar: .current)
        #expect(heading.subtitle(index: 0, count: 1) == heading.subtitle)
        #expect(heading.subtitle(index: 0, count: 7) == heading.subtitle + " · 1/7")
        #expect(heading.subtitle(index: 6, count: 7) == heading.subtitle + " · 7/7")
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
            #expect(ScreenshotTransition.duration(opening: true, fadeOnly: fade) == (fade ? 0.15 : 0.30))
            let didOpen = transition.didOpen()
            #expect(didOpen)
            #expect(transition.acceptsInput)
            let close = transition.close()
            #expect(close)
            #expect(ScreenshotTransition.duration(opening: false, fadeOnly: fade) == (fade ? 0.15 : 0.22))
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

    @Test func imageFillsEachThumbnailWithoutStretching() {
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

    @Test func floatingPreviewKeepsMarginsAndRoundsTheActualVisibleImage() {
        for safe in [CGRect(x: 0, y: 59, width: 402, height: 781), CGRect(x: 50, y: 0, width: 720, height: 355)] {
            for heading in [false, true] {
                let viewport = ScreenshotViewerLayout.viewport(in: safe, showsHeading: heading)
                #expect(safe.contains(viewport) && viewport.minX == safe.minX + 12)
                #expect(viewport.midY == safe.midY && viewport.height < safe.height)
                for aspect: CGFloat in [0.12, 0.46, 1, 2, 10] {
                    let size = ScreenshotViewerLayout.fittedSize(CGSize(width: 100 * aspect, height: 100),
                                                                in: viewport.size)
                    let fit = ScreenshotViewerLayout.Placement(viewport: viewport.size, image: CGRect(origin: .zero, size: size))
                    #expect(fit.frame.width <= viewport.width && fit.frame.height <= viewport.height)
                    #expect(fit.radius > 0 && fit.radius <= 36)
                    #expect(fit.radius <= min(fit.frame.width, fit.frame.height) * 0.25)
                    #expect(fit.scale == 1)
                    let field = ScreenshotViewerLayout.blurFrame(around: fit.frame)
                    #expect(field.contains(fit.frame))
                    #expect(abs(field.midY - fit.frame.midY) < 0.001)
                }
            }
        }
    }

    @Test func shortCropsStayNearTheTapAndLeaveRoomForTheBars() {
        let viewport = CGSize(width: 378, height: 700)
        let strip = CGSize(width: 378, height: 104)
        for y: CGFloat in [-20, 250, 615, 740] {
            let frame = ScreenshotViewerLayout.readingFrame(in: viewport, size: strip, anchorY: y)
            #expect(frame.midY == min(596, max(104, y)))
            #expect(frame.minY >= 52 && frame.maxY <= 648)
            let field = ScreenshotViewerLayout.blurFrame(around: frame, clearAbove: 44)
            #expect(field.minY >= 44 && field.contains(frame))
            let long = ScreenshotViewerLayout.readingFrame(in: viewport, size: CGSize(width: 378, height: 1600), anchorY: y)
            #expect(long == CGRect(origin: .zero, size: viewport))
        }
    }

    @Test func blurReachesTheSameRowsForShortAndTallPictures() {
        let bottomCrop = CGRect(x: 12, y: 572, width: 378, height: 164)
        let task = CGRect(x: 12, y: 130, width: 378, height: 327)
        let portrait = CGRect(x: 12, y: 165, width: 378, height: 436)
        for card in [bottomCrop, task, portrait] {
            let field = ScreenshotViewerLayout.blurFrame(around: card, clearAbove: card == task ? nil : 85)
            #expect(field.contains(card))
            #expect((200...220).contains(field.maxY - card.maxY))
            #expect(field.minX <= card.minX - 48 && field.maxX >= card.maxX + 48)
        }
        let bottomField = ScreenshotViewerLayout.blurFrame(around: bottomCrop, clearAbove: 85)
        #expect(bottomField.minY > 350 && bottomField.minY <= bottomCrop.minY - 160)
        #expect(ScreenshotViewerLayout.blurFrame(around: portrait, clearAbove: 85).minY == 85)
    }

    @Test func progressiveBlurSoftensTextBeforeTheStrongestBand() {
        let bands = ScreenshotViewerLayout.blurBands
        #expect(bands.count == 3)
        for band in bands {
            #expect(band.intensity > 0 && band.intensity < 0.5)
            #expect(band.feather > 0 && band.feather < band.reach)
        }
        for (outer, inner) in zip(bands, bands.dropFirst()) {
            #expect(outer.intensity < inner.intensity)
            #expect(outer.reach > inner.reach)
            #expect(outer.reach - outer.feather < inner.reach)
        }
        // At the distance of the task text and the gallery scope control,
        // there is always a soft layer behind the stronger fading layer.
        for distance: CGFloat in [20, 85, 112] {
            let active = bands.filter { $0.reach > distance }
            #expect(active.count >= 2)
        }
        #expect(bands.filter { $0.reach > 160 }.count == 1)
        #expect(bands.allSatisfy { $0.reach < 220 })
    }

    @Test func galleryTitleDoesNotPushAllBlurOutOfTheScopeBar() {
        let card = CGRect(x: 12, y: 231, width: 378, height: 228)
        let bands = ScreenshotViewerLayout.blurBands
        for band in bands {
            let frame = ScreenshotViewerLayout.blurFrame(around: card, clearAbove: 111, band: band)
            let fade = band.upperFeather(available: card.minY - frame.minY)
            #expect(frame.minY >= 111)
            #expect(fade > 0 && fade <= band.feather)
            #expect(band.upperFeather(available: band.reach) == band.feather)
            if frame.minY <= 137 && band.reach > 150 {
                #expect(frame.minY + fade <= 137)
            }
        }
    }

    @Test func thumbnailAndReadingClipsStayCoveredThroughoutExpansionAndReturn() {
        let viewport = CGSize(width: 366, height: 700)
        let source = CGRect(x: 296, y: 320, width: 56, height: 44)
        // Portrait, letterboxed, scrolled long document and a zoomed image.
        for image in [CGRect(x: 23, y: 0, width: 320, height: 700), CGRect(x: 0, y: 290, width: 366, height: 120),
                      CGRect(x: 0, y: -840, width: 366, height: 1600), CGRect(x: -120, y: -75, width: 732, height: 840)] {
            let from = ScreenshotViewerLayout.Placement(viewport: viewport, image: image, thumbnail: source, sourceRadius: 8)
            let to = ScreenshotViewerLayout.Placement(viewport: viewport, image: image)
            #expect(from.frame == source && from.radius == 8 && to.radius > from.radius)
            for step in 0...40 {
                let t = CGFloat(step) / 40
                func mix(_ start: CGFloat, _ end: CGFloat) -> CGFloat { start + (end - start) * t }
                let scale = mix(from.scale, to.scale)
                let x = mix(from.contentCenter.x, to.contentCenter.x) + (image.minX - viewport.width / 2) * scale
                let y = mix(from.contentCenter.y, to.contentCenter.y) + (image.minY - viewport.height / 2) * scale
                let width = mix(from.frame.width, to.frame.width)
                let height = mix(from.frame.height, to.frame.height)
                let radius = mix(from.radius, to.radius)
                #expect(x <= 0.001 && y <= 0.001 && radius <= min(width, height) / 2)
                #expect(x + image.width * scale >= width - 0.001)
                #expect(y + image.height * scale >= height - 0.001)
            }
        }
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

    @Test func singlePreviewKeepsBlurBehindTheInteractiveImage() throws {
        let schema = Schema([PersistentTaskScreenshot.self])
        let store = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let item = try #require(ScreenshotPeek(taskID: UUID(), source: ScreenshotBackdropSource(),
                                               radius: 8, thumbnail: UIImage(), gallery: nil))
        let browser = ScreenshotBrowser(item: item, container: store) {}
        defer { browser.stopViewing() }
        browser.view.frame = CGRect(x: 0, y: 0, width: 390, height: 680)
        browser.beginAppearanceTransition(true, animated: false)
        browser.endAppearanceTransition()
        let layers = browser.view.subviews + browser.view.subviews.flatMap(\.subviews)
        let blur = try #require(layers.compactMap { $0 as? ScreenshotPeekBackdrop }.first)
        #expect(!blur.isUserInteractionEnabled && blur.accessibilityElementsHidden)
        #expect(blur.alpha == 1)
        #expect(layers.flatMap(\.subviews).contains { $0 is ScreenshotPager })
        #expect(item.currentSource === item.source && item.heading == nil)
    }

    @Test func galleryOpensInPlaceAndUsesOneImageThroughBothClips() throws {
        let schema = Schema([PersistentTaskScreenshot.self])
        let store = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let entry = GalleryTask(task: Item(id: UUID(), creatorID: UUID(), title: "截图", status: .inProgress,
                                           createdAt: .now, updatedAt: .now, isDraft: false))
        let gallery = ScreenshotGalleryPages(
            content: GalleryContent(tasks: [entry], calendar: .current, scope: .pending),
            registry: ScreenshotTileRegistry(), calendar: .current,
            reveal: { _ in }
        )
        gallery.registry.update([entry])
        let image = UIGraphicsImageRenderer(size: CGSize(width: 90, height: 160)).image { _ in }
        let item = try #require(ScreenshotPeek(taskID: entry.id, source: ScreenshotBackdropSource(),
                                               radius: 18, thumbnail: image, gallery: gallery))
        let browser = ScreenshotBrowser(item: item, container: store) { Issue.record("意外关闭截图") }
        defer { browser.stopViewing() }
        let frame = CGRect(x: 0, y: 0, width: 390, height: 680)
        browser.view.frame = frame
        browser.beginAppearanceTransition(true, animated: false)
        browser.view.layoutIfNeeded()
        browser.endAppearanceTransition()
        let layers = browser.view.subviews + browser.view.subviews.flatMap(\.subviews)
        #expect(layers.contains { $0 is ScreenshotPeekBackdrop })
        #expect(browser.view.accessibilityViewIsModal)
        let pager = try #require(layers.flatMap(\.subviews).compactMap { $0 as? ScreenshotPager }.first)
        #expect(!pager.clipsToBounds && pager.superview?.clipsToBounds == true)
        let page = try #require(pager.current)
        let viewport = ScreenshotViewerLayout.viewport(in: browser.view.safeAreaLayoutGuide.layoutFrame, showsHeading: true)
        #expect(page.bounds.size == viewport.size)
        let reader = page.picture.superview
        let initial = page.visibleFrame
        let shadow = try #require(page.subviews.compactMap { $0 as? UIImageView }.first)
        #expect(!shadow.isHidden && shadow.frame.contains(initial) && shadow.frame.width > initial.width)
        let target = CGRect(x: 18, y: 76, width: 90, height: 160)
        page.place(at: target, radius: 15)
        #expect(page.visibleFrame == target && page.cornerRadius == 15)
        #expect(shadow.alpha == 0)
        page.place()
        #expect(page.visibleFrame == initial && page.cornerRadius == 36)
        #expect(shadow.alpha == 1 && shadow.frame.contains(initial))
        #expect(page.picture.superview === reader && page.picture.image === image)
        #expect(pager.accessibilityValue?.contains("加入") == true)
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
