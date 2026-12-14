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

    @Test func tabSwitchRetainsOnlyTheOutgoingPageAndHonorsTheLatestTap() {
        let router = AppRouter()
        var motion = HomeTabMotion.idle
        for destination in [RootSurface.routines, .screenshots] {
            let old = router.currentSurface
            router.selectTab(destination)
            motion = motion.selecting(router.currentSurface, from: old)
            #expect(motion.page(for: router.currentSurface) == .today)
            #expect(router.currentSurface.composer == destination.composer)
        }
        #expect(HomeTabMotion.entering.page(for: router.currentSurface) == .screenshots)
        #expect(HomeTabMotion.idle.page(for: router.currentSurface) == .screenshots)
        #expect(motion.selecting(.today, from: .screenshots) == .idle)
        #expect(HomeTabMotion.entering.selecting(.today, from: .screenshots).page(for: .today) == .today)
        #expect(HomeTabMotion.idle.selecting(.today, from: .today) == .idle)
        #expect(router.scrollToTopRevision == 0)
    }

    @Test func wholePageFadeHasNoRowDelayOrReducedMotionDisplacement() {
        let phases: [HomeTabMotion] = [.leaving(.today), .entering, .idle]
        #expect(phases.map { $0.offset(reduceMotion: false) } == [-4, 8, 0])
        #expect(phases.allSatisfy { $0.offset(reduceMotion: true) == 0 })
        for reduced in [true, false] {
            let duration = phases.reduce(0.0) { $0 + $1.duration(reduceMotion: reduced) }
            #expect(abs(duration - (reduced ? 0.15 : 0.26)) < 0.001)
        }
    }

    @Test(arguments: [320.0, 375.0, 390.0, 402.0, 430.0, 440.0])
    func portraitMarginsMatchTheBottomSafeArea(width: CGFloat) {
        let layout = HomeTabBarLayout(width: width, bottomSafeArea: 34, cornerRadius: 0, compactHeight: false)
        let side = (width - layout.tabWidth - HomeTabBarLayout.spacing - HomeTabBarLayout.diameter) / 2
        #expect(side == 34)
        #expect(side == 34 + layout.bottomPadding)
        #expect(layout.tabWidth >= 3 * 44)
        // The 402pt capture had 26pt sides and 44pt below the two controls.
        if width == 402 { #expect(layout.tabWidth == 260) }
    }

    @Test func cornerCentersRespectSafeAreaAndLandscapeUsesCompactWidth() {
        let largeCorner = HomeTabBarLayout(width: 440, bottomSafeArea: 34, cornerRadius: 68, compactHeight: false)
        let side = (440 - largeCorner.tabWidth - HomeTabBarLayout.spacing - HomeTabBarLayout.diameter) / 2
        #expect(side + HomeTabBarLayout.diameter / 2 == 68)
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
        #expect(HomeTabBarLayout.diameter == 62 && HomeTabBarLayout.spacing == 12)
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
