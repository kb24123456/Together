import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Together

@MainActor
struct RootTabTests {
    @Test func standaloneTabOrderContainsOnlyPages() {
        #expect(RootSurface.allCases == [.today, .routines, .screenshots])
    }

    @Test func homeActionsFitTheCanvasAndReuseTheTabCalendar() {
        let canvas = CGRect(x: 0, y: 0, width: 24, height: 24)
        for icon in HomeActionIcon.allCases {
            let bounds = icon.path.cgPath.boundingBoxOfPath
            #expect(!bounds.isEmpty)
            #expect(canvas.insetBy(dx: 1, dy: 1).contains(bounds))
        }
        #expect(HomeActionIcon.settings.path.boundingRect == CGRect(x: 3, y: 8, width: 18, height: 8))
        let calendar = HomeTabArtwork(surface: .routines, active: false, progress: 1)
        let outline = calendar.back.cgPath.boundingBoxOfPath.union(calendar.outline.cgPath.boundingBoxOfPath)
        #expect(HomeActionIcon.week.path.cgPath.boundingBoxOfPath == outline)
    }

    @Test func swipeIconsFitIncludingStrokesAndKeepDistinctActions() {
        let canvas = CGRect(x: 0, y: 0, width: 24, height: 24)
        for icon in TaskSwipeIcon.allCases {
            let bounds = icon.artwork.cgPath.boundingBoxOfPath
            #expect(canvas.insetBy(dx: 1, dy: 1).contains(bounds))
            #expect(bounds.width >= 17 && bounds.height >= 17)
        }
        let calendar = HomeActionIcon.week.path.strokedPath(StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round))
        #expect(TaskSwipeIcon.nextWorkday.artwork.cgPath.boundingBoxOfPath == calendar.cgPath.boundingBoxOfPath)
        #expect(TaskSwipeIcon.nextWorkday.artwork != calendar)
        #expect(!TaskSwipeIcon.setUrgent.artwork.contains(CGPoint(x: 10, y: 10)))
        #expect(TaskSwipeIcon.clearUrgent.artwork.contains(CGPoint(x: 10, y: 10)))
    }

    @Test func profileAndTabArtworkFitTheirCanvasThroughoutPlayback() {
        let bounds = CGRect(x: 0, y: 0, width: 24, height: 24).insetBy(dx: 0.825, dy: 0.825)
        for icon in ProfileIcon.allCases {
            #expect(bounds.contains(icon.path.cgPath.boundingBoxOfPath))
        }
        for page in [RootSurface.routines, .screenshots] {
            for step in -1...60 {
                let art = HomeTabArtwork(surface: page, active: step >= 0, progress: CGFloat(max(0, step)) / 60)
                var parts = [art.back, art.outline, art.detail]
                if let flip = art.page {
                    parts += [flip.sheet, flip.edge, flip.marks]
                }
                parts.removeAll { $0.isEmpty }
                #expect(!parts.isEmpty)
                for part in parts {
                    #expect(bounds.contains(part.cgPath.boundingBoxOfPath))
                }
            }
        }
    }

    @Test func mascotBlinksOnceAndKeepsTheSharedStaticPoseAtRest() {
        let neutral = TaskFollowMascotView(colorScheme: .dark)
        #expect(neutral.eyeOpenness == 1)
        let frames = (0...100).map { step in
            HomeTabArtwork(surface: .today, active: true, progress: CGFloat(step) / 100).eyeOpenness
        }
        #expect(frames.first == 1 && frames.last == 1)
        #expect(frames[35] > 0.13 && frames[35] < 0.15)
        #expect(zip(frames, frames.dropFirst()).filter { $0.0 >= 0.5 && $0.1 < 0.5 }.count == 1)
        #expect(HomeTabArtwork(surface: .today, active: false, progress: 0.35).eyeOpenness == 1)
    }

    @Test func calendarTurnsFromTheBindingAndRevealsTwoStrokesInOrder() throws {
        func calendar(_ t: CGFloat) -> HomeTabArtwork {
            HomeTabArtwork(surface: .routines, active: true, progress: t)
        }
        let first = calendar(0)
        let midway = calendar(0.3)
        let previous = try #require(first.page)
        let folded = try #require(midway.page)
        #expect(previous.sheet.boundingRect.minY == folded.sheet.boundingRect.minY)
        #expect(folded.edge.boundingRect.midY < previous.edge.boundingRect.midY)
        #expect(midway.detail.isEmpty)
        let short = calendar(0.5)
        #expect(!short.detail.isEmpty && short.detail.boundingRect.maxY < 12)
        let settled = calendar(1)
        #expect(settled.page == nil)
        #expect(settled.detail.boundingRect.maxY > 15)
        #expect(first.outline == settled.outline && first.back == settled.back)
        #expect(previous.marks.boundingRect == settled.detail.boundingRect)
        #expect(calendar(0).page?.sheet == previous.sheet)
        let inactive = HomeTabArtwork(surface: .routines, active: false, progress: 0.3)
        #expect(inactive.page == nil && inactive.detail == settled.detail)
    }

    @Test func stackedPhotosStillLiftAndSettle() {
        let lifted = HomeTabArtwork(surface: .screenshots, active: true, progress: 0.4)
        let stacked = HomeTabArtwork(surface: .screenshots, active: true, progress: 1)
        #expect(lifted.back.boundingRect.minY < stacked.back.boundingRect.minY)
        for page in RootSurface.allCases {
            let inactive = HomeTabArtwork(surface: page, active: false, progress: 0.3)
            let resting = HomeTabArtwork(surface: page, active: false, progress: 1)
            #expect(inactive.detail == resting.detail && inactive.back == resting.back)
        }
    }

    @Test(arguments: RootSurface.allCases)
    func settingsPreserveTabUntilAnExplicitReset(_ surface: RootSurface) {
        let router = AppRouter()
        router.currentSurface = surface
        router.isProfilePresented = true
        for target in RootSurface.allCases { router.selectTab(target) }
        #expect(router.currentSurface == surface)
        #expect(router.scrollToTopRevision == 0)
        router.isProfilePresented = false
        #expect(router.currentSurface == surface)
        router.isProfilePresented = true
        router.resetToToday()
        #expect(!router.isProfilePresented)
        #expect(router.currentSurface == .today)
        #expect(router.scrollToTopRevision == 0)
    }

    @Test func rapidTabChangesAndReversalsUseTheLatestPageWithoutScrolling() {
        for start in RootSurface.allCases {
            for next in RootSurface.allCases where next != start {
                let router = AppRouter()
                router.currentSurface = start
                for target in [next, start, next] + RootSurface.allCases.filter({ $0 != next && $0 != start }) {
                    router.selectTab(target)
                    #expect(router.currentSurface == target)
                    #expect(router.currentSurface.composer == target.composer)
                    #expect(router.scrollToTopRevision == 0)
                }
                router.selectTab(router.currentSurface)
                #expect(router.scrollToTopRevision == 1)
            }
        }
    }

    @Test(arguments: [320.0, 375.0, 390.0, 402.0, 430.0, 440.0])
    func portraitMarginsMatchTheBottomSafeArea(width: CGFloat) {
        let layout = HomeTabBarLayout(width: width, bottomSafeArea: 34, cornerRadius: 0, compactHeight: false)
        let side = (width - layout.tabWidth - HomeTabBarLayout.spacing - HomeTabBarLayout.hitDiameter) / 2
        #expect(side == 34)
        #expect(side == 34 + layout.bottomPadding)
        #expect(layout.tabWidth >= 3 * 44)
        // The 402pt capture had 26pt sides and 44pt below the two controls.
        if width == 402 { #expect(layout.tabWidth == 260) }
    }

    @Test func cornerCentersRespectSafeAreaAndLandscapeUsesCompactWidth() {
        let largeCorner = HomeTabBarLayout(width: 440, bottomSafeArea: 34, cornerRadius: 68, compactHeight: false)
        let side = (440 - largeCorner.tabWidth - HomeTabBarLayout.spacing - HomeTabBarLayout.hitDiameter) / 2
        #expect(side + HomeTabBarLayout.hitDiameter / 2 == 68)
        #expect(34 + largeCorner.bottomPadding == side)
        let smallCorner = HomeTabBarLayout(width: 402, bottomSafeArea: 34, cornerRadius: 60, compactHeight: false)
        #expect(smallCorner.bottomPadding == 0 && smallCorner.tabWidth == 260)
        let square = HomeTabBarLayout(width: 375, bottomSafeArea: 0, cornerRadius: 0, compactHeight: false)
        #expect(square.bottomPadding == 20 && square.tabWidth == 261)
        let landscape = HomeTabBarLayout(width: 750, bottomSafeArea: 21, cornerRadius: 62, compactHeight: true)
        #expect(landscape.tabWidth == 276 && landscape.bottomPadding == 0)
    }

    @Test(arguments: [320.0, 375.0, 402.0, 440.0])
    func indicatorStretchesBetweenCentersAndStaysInsideTabTargets(width: CGFloat) {
        let layout = HomeTabBarLayout(width: width, bottomSafeArea: 34, cornerRadius: 0, compactHeight: false)
        let item = layout.itemWidth
        #expect(item >= 44)
        #expect(HomeTabBarLayout.hitDiameter == 62 && HomeTabBarLayout.spacing == 12)
        #expect(HomeTabBarLayout.addButtonDiameter == 48)
        let restingWidth = min(68, item)
        for step in -2...42 {
            let position = CGFloat(step) / 20
            let frame = HomeTabBarLayout.indicatorFrame(position: position, itemWidth: item)
            #expect(frame.minX >= -0.001 && frame.maxX <= layout.tabWidth + 0.001)
            #expect(frame.height == 44)
            if step.isMultiple(of: 20) {
                #expect(frame.width == restingWidth)
                #expect(frame.midX == item * (position + 0.5))
            } else if step.isMultiple(of: 10) {
                #expect(frame.width > restingWidth)
            }
        }
    }

    @Test func scrubTracksNearestTabInBothDirectionsAndClampsAtEdges() {
        let layout = HomeTabBarLayout(width: 412, bottomSafeArea: 34, cornerRadius: 0, compactHeight: false)
        let samples: [(CGFloat, CGFloat)] = [(-50, 0), (45, 0), (90, 0.5), (135, 1), (225, 2), (300, 2)]
        for rtl in [false, true] {
            for (x, expected) in samples {
                let position = layout.position(at: x, rightToLeft: rtl)
                #expect(position == (rtl ? 2 - expected : expected))
            }
        }
    }

    @Test func onlyReleaseCommitsAndOnlyAnActualRetapScrolls() {
        let router = AppRouter()
        var touch = HomeTabTouch(started: .now, initialSelection: .today, position: 0)
        touch.move(to: 0.03, translation: 3)
        #expect(touch.destination(selection: .today, insideBar: true) == .today)
        touch.move(to: 0.55, translation: 44)
        #expect(touch.target == .routines)
        #expect(router.currentSurface.composer == .newTask)
        touch.move(to: 1.9, translation: 152)
        #expect(touch.target == .screenshots)
        #expect(touch.destination(selection: .today, insideBar: false) == nil)
        #expect(touch.destination(selection: .routines, insideBar: true) == nil)
        touch.move(to: 0, translation: 0)
        #expect(touch.destination(selection: .today, insideBar: true) == nil)
        touch.move(to: 1.2, translation: 96)
        if let target = touch.destination(selection: router.currentSurface, insideBar: true) {
            router.selectTab(target)
        }
        #expect(router.currentSurface.composer == .newPeriodicTask)
        #expect(router.scrollToTopRevision == 0)
    }

    @Test func creationRouteDependsOnlyOnCurrentPage() {
        let router = AppRouter()
        #expect(router.currentSurface == .today)
        for page in [RootSurface.routines, .screenshots, .today] {
            router.selectTab(page)
            #expect(router.currentSurface.composer == (page == .routines ? .newPeriodicTask : .newTask))
            #expect(router.activeComposer == nil)
            #expect(router.scrollToTopRevision == 0)
        }
    }

    @Test func pendingExternalComposerBlocksTabChangesUntilDismissed() {
        let router = AppRouter()
        router.selectTab(.screenshots)
        router.requestComposer(.newTask)
        router.selectTab(.routines)
        #expect(router.currentSurface == .screenshots)
        router.resetToToday()
        #expect(router.currentSurface == .today && router.activeComposer == nil)
    }

    @Test func repeatedTapOnlyScrollsTheCurrentTab() {
        let router = AppRouter()
        for tab in [RootSurface.screenshots, .today, .routines] {
            let before = router.scrollToTopRevision
            router.selectTab(tab)
            #expect(router.scrollToTopRevision == before)
            router.selectTab(tab)
            #expect(router.scrollToTopRevision == before + 1)
            #expect(router.currentSurface == tab)
        }
    }
}
