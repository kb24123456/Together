import Foundation
import Observation
import UIKit

/// A single character survives its native navigation-bar presentation surfaces.
@MainActor
@Observable
final class MascotPlaybackSession {
    let controller = MascotController(stories: MascotStoryBook())
    private(set) var ownership = MascotPlaybackOwnership()
    private(set) var animationAllowed = false
    private(set) var isShowingUpdateNotice = false

    private var homeContext = MascotContext()
    @ObservationIgnored private var isDark = false
    @ObservationIgnored private let visual = MascotVisualTransfer()
    @ObservationIgnored private var isInteractivelyReturning = false
    @ObservationIgnored private var surfaceVisible = true
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var noticeID: UUID?
    @ObservationIgnored private var contactOwner: UUID?

    init() {
        controller.canPlayStory = { [weak self] in self?.runtime.canvas.isRendering == true }
        controller.didPlayStory = { [weak self] episode in self?.runtime.didPlay(episode) == true }
        controller.onPresentationChange = { [weak self] in
            self?.synchronize()
        }
        visual.onDock = { [weak self] surface in
            self?.didDock(at: surface)
        }
        visual.onNoticeActiveChange = { [weak self] active in
            guard let self else { return }
            self.isShowingUpdateNotice = active
            if !active {
                self.noticeTask?.cancel()
                self.noticeTask = nil
                self.noticeID = nil
            }
        }
        visual.onNoticePresented = { [weak self] request in
            self?.scheduleNoticeDismissal(request)
        }
    }

    var isEditing: Bool { ownership.editorID != nil }
    var runtime: MascotRuntime { visual.artwork.runtime }

    func editor(id: UUID) -> MascotEditorHandle {
        MascotEditorHandle(session: self, id: id)
    }

    func updateHomeContext(_ context: MascotContext, observingToday: Bool = true, changedPage: Bool = false) {
        if observingToday && !context.hasOverdueTasks { runtime.observeNoOverdueTasks() }
        homeContext = context
        if changedPage || !context.isVisible || context.isInteracting { cancelContact() }
        if !context.isVisible { cancelUpdateNotice() }
        if !isEditing || ownership.isReturning { applyContext() }
    }

    func press(_ point: SIMD2<Float>, from id: UUID, began: Bool) -> Bool {
        if began {
            guard contactOwner == nil, surfaceVisible, homeContext.isVisible,
                  !isEditing, !homeContext.isInteracting, !isShowingUpdateNotice else { return false }
            contactOwner = id
            if animationAllowed { applyContext() }
        }
        guard contactOwner == id else { return false }
        if animationAllowed { runtime.press(point, began: began) }
        return true
    }

    @discardableResult
    func release(from id: UUID, cancelled: Bool, reply: MascotIdleExpression? = nil) -> Bool {
        guard contactOwner == id else { return false }
        contactOwner = nil
        guard animationAllowed else { return !cancelled }
        let isTap = !cancelled && runtime.isTap
        let isHug = !cancelled && runtime.isHug
        applyContext()
        if let reply, !cancelled {
            runtime.release(cancelled: true)
            return controller.answerContact(reply)
        }
        let alternate = (isTap && controller.answerTap()) || (isHug && controller.answerContact(.heart))
        runtime.release(cancelled: cancelled || alternate)
        return !cancelled
    }

    private func cancelContact() {
        guard contactOwner != nil else { return }
        contactOwner = nil
        runtime.release(cancelled: true)
    }

    func followPage(_ direction: SIMD2<Float>, duration: Float) {
        guard contactOwner == nil, animationAllowed, homeContext.isVisible, !isEditing,
              !isShowingUpdateNotice else { return }
        runtime.look(direction, duration: duration)
    }

    @discardableResult
    func beginEditing(id: UUID) -> Bool {
        cancelUpdateNotice()
        let startsNewSession = ownership.editorID == nil
        guard ownership.beginEditing(id: id) else { return false }
        guard startsNewSession else { return true }
        cancelContact()
        visual.prepare(from: .home, to: .editor(id))
        applyContext()
        return true
    }

    func beginReturn(id: UUID) {
        guard ownership.beginReturn(id: id) else { return }
        visual.prepare(from: .editor(id), to: .home)
        // The same artwork puts the pencil away while travelling home.
        applyContext()
    }

    func finishEditing(id: UUID) {
        guard ownership.finishEditing(id: id) else { return }
        isInteractivelyReturning = false
        visual.arrive(at: .home)
        applyContext()
    }

    func setEnvironment(animationAllowed: Bool, isDark: Bool, surfaceVisible: Bool) {
        self.isDark = isDark
        self.surfaceVisible = surfaceVisible
        if !surfaceVisible { cancelUpdateNotice() }
        if self.animationAllowed != animationAllowed || !surfaceVisible, contactOwner != nil {
            cancelContact()
            applyContext()
        }
        if self.animationAllowed != animationAllowed {
            self.animationAllowed = animationAllowed
            controller.setPlaybackAllowed(animationAllowed)
            if animationAllowed { applyContext() }
        }
        synchronize()
    }

    func recordTextInput(from surface: MascotSurface) {
        guard !isInteractivelyReturning, ownership.acceptsInput(from: surface) else { return }
        controller.recordTextInput()
    }

    func stopTyping(from surface: MascotSurface) {
        guard !isInteractivelyReturning, ownership.acceptsInput(from: surface) else { return }
        controller.stopTyping()
    }

    func staticAssetName(for surface: MascotSurface) -> String {
        switch surface {
        case .launch: return "MascotIdle"
        case .editor: return "MascotHolding"
        case .home:
            let context = homeContext
            if context.isProcessing { return "MascotThinking" }
            return context.hasOverdueTasks ? "MascotConcerned" : "MascotIdle"
        }
    }

    func presentUpdateNotice(_ feedback: TaskUpdateFeedback) {
        guard !isEditing, homeContext.isVisible else { return }
        noticeTask?.cancel()
        noticeTask = nil
        noticeID = feedback.id
        let message = feedback.message()
        visual.showNotice(MascotNoticeRequest(
            id: feedback.id, message: message, announcement: "\(feedback.title)，\(message)"
        ))
    }

    func presentBatchSnoozeNotice(count: Int) {
        guard count > 0, !isEditing, homeContext.isVisible else { return }
        let id = UUID()
        let message = "已推迟 \(count) 项到下个工作日"
        noticeTask?.cancel()
        noticeTask = nil
        noticeID = id
        visual.showNotice(MascotNoticeRequest(id: id, message: message, announcement: message))
    }

    func cancelUpdateNotice() {
        noticeTask?.cancel()
        noticeTask = nil
        noticeID = nil
        visual.cancelNotice()
    }

    private func scheduleNoticeDismissal(_ request: MascotNoticeRequest) {
        guard noticeID == request.id else { return }
        noticeTask?.cancel()
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: request.announcement)
        }
        let duration: TimeInterval = UIAccessibility.isVoiceOverRunning ? 5 : 2.6
        noticeTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard let self, self.noticeID == request.id else { return }
            self.visual.dismissNotice(id: request.id)
        }
    }

    func departLaunch() {
        visual.departLaunch()
    }

    func register(_ anchor: MascotAnchorView) {
        visual.register(anchor)
        synchronize()
    }

    func unregister(_ anchor: MascotAnchorView) { visual.unregister(anchor) }
    func anchorChanged(_ anchor: MascotAnchorView) { visual.anchorChanged(anchor) }
    func galleryHostChanged(_ host: GalleryMascotContainer) { visual.galleryHostChanged(host) }

    func editorLayoutDidChange(id: UUID, observer: UIViewController) {
        guard ownership.editorID == id else { return }
        visual.editorLayoutChanged(observer: observer)
    }

    func coordinateEditorTransition(
        id: UUID, returning: Bool,
        coordinator: any UIViewControllerTransitionCoordinator,
        observer: UIViewController
    ) {
        guard ownership.editorID == id else { return }
        if returning && !ownership.isReturning {
            isInteractivelyReturning = true
            applyContext()
        }
        visual.coordinate(
            from: returning ? .editor(id) : .home,
            to: returning ? .home : .editor(id),
            coordinator: coordinator, observer: observer
        )
    }

    func editorDidAppear(id: UUID) {
        guard ownership.editorID == id, !ownership.isReturning else { return }
        visual.arrive(at: .editor(id))
        if isInteractivelyReturning { runtime.recoverPencil() }
        isInteractivelyReturning = false
        applyContext()
    }

    func editorDidDisappear(id: UUID) {
        guard ownership.editorID == id else { return }
        // A covering child sheet can also cause this callback. Only root onDismiss
        // finishes editing; native artwork attachment independently pauses rendering.
        synchronize()
    }

    private func applyContext() {
        if isEditing {
            controller.updateContext(
                isVisible: true,
                isEditing: !ownership.isReturning && !isInteractivelyReturning,
                isProcessing: (ownership.isReturning || isInteractivelyReturning) && homeContext.isProcessing,
                hasOverdueTasks: (ownership.isReturning || isInteractivelyReturning) && homeContext.hasOverdueTasks
            )
        } else {
            controller.updateContext(
                isVisible: homeContext.isVisible,
                isProcessing: homeContext.isProcessing,
                hasOverdueTasks: homeContext.hasOverdueTasks,
                isInteracting: homeContext.isInteracting || contactOwner != nil,
                allowsStories: homeContext.allowsStories
            )
        }
        synchronize()
    }

    private func didDock(at surface: MascotSurface) {
        guard case let .editor(id) = surface,
              ownership.arriveAtEditor(id: id) else { return }
    }

    private func synchronize() {
        visual.update(
            presentation: controller.presentation,
            staticAsset: staticAssetName(for: ownership.surface),
            motionAllowed: animationAllowed,
            visible: surfaceVisible && (isEditing || homeContext.isVisible),
            isDark: isDark
        )
    }
}

/// A stale input/focus callback can only affect the editor that owns this handle.
@MainActor
struct MascotEditorHandle {
    let session: MascotPlaybackSession
    let id: UUID

    var surface: MascotSurface { .editor(id) }
    func recordTextInput() { session.recordTextInput(from: surface) }
    func stopTyping() { session.stopTyping(from: surface) }
    func beginReturn() { session.beginReturn(id: id) }
}
