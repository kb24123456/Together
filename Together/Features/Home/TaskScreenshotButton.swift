import SwiftData
import SwiftUI
import UIKit

extension EnvironmentValues {
    @Entry var isScreenshotEditorPresented = false
    @Entry fileprivate var taskScreenshots: [UUID: PersistentTaskScreenshot] = [:]
    @Entry fileprivate var screenshotPeek: Binding<ScreenshotPeek?> = .constant(nil)
    @Entry fileprivate var screenshotSpace: Namespace.ID?
    @Entry fileprivate var screenshotBackdrop: ScreenshotBackdropSource?
}

// Only the shortcut editor blurs the whole underlying surface.
struct ScreenshotBackgroundBlur: ViewModifier {
    @Environment(\.isScreenshotEditorPresented) private var editing
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { view in
                view.blur(radius: editing && !reduceTransparency ? 14 : 0)
            }
            .accessibilityHidden(editing)
    }
}

struct ScreenshotTimelineContext<Content: View>: View {
    @Query private var attachments: [PersistentTaskScreenshot]
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .modifier(ScreenshotBackgroundBlur())
            .environment(\.taskScreenshots, Dictionary(attachments.map { ($0.taskID, $0) },
                                                       uniquingKeysWith: { first, _ in first }))
    }
}

// The card and controls observe the handoff locally. The list keeps the same selection until landing.
@Observable
final class ScreenshotPeekInteraction {
    var translation: CGSize = .zero
    var isClosing = false

    var progress: CGFloat {
        ScreenshotViewerLayout.dragProgress(translation)
    }
}

struct ScreenshotPeek: Identifiable {
    let id = UUID()
    let sourceID: UUID
    let sourceFrame: CGRect
    let taskID: UUID
    let thumbnail: UIImage
    let backdrop: UIImage?
    let interaction = ScreenshotPeekInteraction()
    var expanded: Bool { !interaction.isClosing }

    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.15) : .smooth(duration: 0.30)
    }

    static func close(_ selection: Binding<ScreenshotPeek?>, reduceMotion: Bool) {
        guard let current = selection.wrappedValue, current.expanded else { return }
        withAnimation(animation(reduceMotion: reduceMotion), completionCriteria: .logicallyComplete) {
            current.interaction.isClosing = true
        } completion: {
            // An interrupted dismissal must never remove a later preview.
            guard selection.wrappedValue?.id == current.id else { return }
            selection.wrappedValue = nil
        }
    }

    // Fetch and decode at display resolution without passing a live SwiftData model across actors.
    @concurrent
    static func loadImage(taskID: UUID, container: ModelContainer, size: CGSize) async -> UIImage? {
        guard !Task.isCancelled, size.width > 0, size.height > 0 else { return nil }
        let context = ModelContext(container)
        var query = FetchDescriptor<PersistentTaskScreenshot>(predicate: #Predicate { $0.taskID == taskID })
        query.fetchLimit = 1
        guard let attachment = try? context.fetch(query).first, let data = attachment.image,
              !Task.isCancelled, let image = UIImage(data: data) else { return nil }
        return image.preparingThumbnail(of: size) ?? image.preparingForDisplay()
    }
}

struct TaskScreenshotButton: View {
    let taskID: UUID
    @Environment(\.taskScreenshots) private var screenshots
    @Environment(\.screenshotPeek) private var selection
    @Environment(\.screenshotSpace) private var space
    @Environment(\.screenshotBackdrop) private var backdrop
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var thumbnailID = UUID()

    var body: some View {
        if let data = screenshots[taskID]?.thumbnail, let thumbnail = UIImage(data: data), let space {
            GeometryReader { proxy in
                Button {
                    guard selection.wrappedValue == nil else { return }
                    let source = proxy.frame(in: .named(space))
                    guard !source.isEmpty else { return }
                    let peek = ScreenshotPeek(sourceID: thumbnailID, sourceFrame: source,
                                              taskID: taskID, thumbnail: thumbnail,
                                              backdrop: reduceTransparency ? nil : backdrop?.capture(excluding: source))
                    withAnimation(ScreenshotPeek.animation(reduceMotion: reduceMotion)) {
                        selection.wrappedValue = peek
                    }
                } label: {
                    Image(uiImage: thumbnail).resizable().scaledToFill()
                        .frame(width: 56, height: 44)
                        .clipShape(.rect(cornerRadius: 8, style: .continuous))
                        .opacity(selection.wrappedValue?.sourceID == thumbnailID ? 0 : 1)
                        .animation(reduceMotion ? .easeInOut(duration: 0.15) : nil,
                                   value: selection.wrappedValue?.sourceID)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看待办截图")
            }
            .frame(width: 56, height: 44)
            .task {
                if !reduceTransparency { await ScreenshotPeekBackdrop.preparation.value }
            }
            .onDisappear {
                if selection.wrappedValue?.sourceID == thumbnailID { selection.wrappedValue = nil }
            }
        }
    }
}

// Toolbar items stay mounted. Animate the controls inside their native slots.
struct ScreenshotControlVisibility: ViewModifier {
    let peek: ScreenshotPeek?
    var isCloseButton = false
    // Bottom items wait for their native shared backgrounds before revealing their labels.
    var followsDrag = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let expanded = peek?.expanded == true
        let visible = isCloseButton == expanded
        let interactive = isCloseButton ? expanded : peek == nil
        let reveal = expanded ? (followsDrag ? peek?.interaction.progress ?? 0 : 0) : 1
        let opacity = isCloseButton ? 1 - reveal : reveal
        let animation: Animation = (followsDrag && !expanded) || reduceMotion
            ? ScreenshotPeek.animation(reduceMotion: reduceMotion)
            : .easeInOut(duration: visible ? 0.21 : 0.16).delay(visible ? 0.045 : 0)
        content
            .blur(radius: reduceMotion ? 0 : (1 - opacity) * 9)
            .opacity(opacity)
            .animation(animation, value: visible)
            .allowsHitTesting(interactive)
            .accessibilityHidden(!interactive)
    }
}

struct ScreenshotPeekCloseButton: View {
    @Binding var selection: ScreenshotPeek?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button("关闭截图", systemImage: "xmark") {
            ScreenshotPeek.close($selection, reduceMotion: reduceMotion)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .modifier(ScreenshotControlVisibility(peek: selection, isCloseButton: true))
    }
}

struct ScreenshotPeekLayer: ViewModifier {
    @Binding var selection: ScreenshotPeek?
    @Namespace private var space
    @GestureState private var dragging = false
    @State private var backdrop = ScreenshotBackdropSource()
    @Environment(AppContext.self) private var appContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isScreenshotEditorPresented) private var editing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let hidden = scenePhase != .active || appContext.sessionStore.isAppLocked || editing
        content
            .background { ScreenshotBackdropAnchor(source: backdrop).allowsHitTesting(false) }
            .allowsHitTesting(selection == nil)
            .accessibilityHidden(selection != nil)
            .overlay {
                GeometryReader { proxy in
                    ZStack {
                        if let selection, !hidden {
                            ScreenshotPeekMotion(item: selection, viewport: proxy.size,
                                                 reduceMotion: reduceMotion, reduceTransparency: reduceTransparency)
                                .id(selection.id)
                                .transition(.identity)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .contentShape(Rectangle())
                    .gesture(dismissGesture)
                    .onChange(of: dragging) { _, active in
                        // A cancelled drag does not receive onEnded.
                        if !active { resetDrag() }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("待办截图")
                    .accessibilityHint("轻点收起")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, close)
                    .accessibilityAction(.escape, close)
                    .onChange(of: proxy.size) { _, _ in
                        if selection != nil { selection = nil }
                    }
                }
                .allowsHitTesting(selection != nil && !hidden)
                .accessibilityHidden(selection == nil || hidden)
            }
            .coordinateSpace(name: space)
            .environment(\.screenshotSpace, space)
            .environment(\.screenshotBackdrop, backdrop)
            .environment(\.screenshotPeek, $selection)
            .onChange(of: hidden) { _, hidden in
                if hidden { selection = nil }
            }
    }

    private func close() {
        ScreenshotPeek.close($selection, reduceMotion: reduceMotion)
    }

    private func resetDrag() {
        guard let selection, selection.expanded, selection.interaction.translation != .zero else { return }
        withAnimation(.smooth(duration: reduceMotion ? 0.15 : 0.24)) {
            selection.interaction.translation = .zero
        }
    }

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named(space))
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { value in
                guard let selection, selection.expanded else { return }
                // Keep DragGesture's velocity-tracking transaction for the next spring.
                selection.interaction.translation = value.translation
            }
            .onEnded { value in
                if ScreenshotViewerLayout.shouldDismiss(value.translation, velocity: value.velocity) {
                    // Keep the release offset until the flight reaches the original thumbnail.
                    close()
                } else {
                    resetDrag()
                }
            }
            .exclusively(before: TapGesture().onEnded { close() })
    }
}

// Only supply endpoints. SwiftUI interpolates the built-in transform and clip modifiers.
private struct ScreenshotPeekMotion: View {
    let item: ScreenshotPeek
    let viewport: CGSize
    let reduceMotion: Bool
    let reduceTransparency: Bool
    @State private var presented = false
    @State private var settled = false

    var body: some View {
        let size = ScreenshotViewerLayout.fittedSize(item.thumbnail.size, in: viewport)
        if size.width > 0, size.height > 0 {
            let target = CGRect(x: (viewport.width - size.width) / 2, y: (viewport.height - size.height) / 2,
                                width: size.width, height: size.height)
            let expanded = presented && item.expanded
            let dragged = reduceMotion ? target : ScreenshotViewerLayout.dragged(target, translation: item.interaction.translation)
            let rect = expanded || reduceMotion ? dragged : item.sourceFrame
            let transform = ScreenshotViewerLayout.transform(from: target, to: rect)
            let radius = expanded || reduceMotion ? ScreenshotViewerLayout.cornerRadius(for: size) : 8 / transform.scale

            ZStack {
                if !reduceTransparency, let backdrop = item.backdrop {
                    ScreenshotPeekBackdrop(image: backdrop, viewport: viewport, card: dragged,
                                           corner: ScreenshotViewerLayout.cornerRadius(for: size),
                                           strength: 1 - item.interaction.progress)
                        .opacity(expanded ? 1 : 0)
                }
                ScreenshotPeekImage(item: item, displaySize: size, settled: settled)
                    .frame(width: size.width, height: size.height)
                    .clipShape(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .size(transform.crop)
                            .offset(x: (size.width - transform.crop.width) / 2,
                                    y: (size.height - transform.crop.height) / 2)
                    )
                    .scaleEffect(transform.scale)
                    .shadow(color: .black.opacity(expanded ? 0.13 : 0), radius: 12, y: 4)
                    .offset(transform.offset)
                    .opacity(reduceMotion && !expanded ? 0 : 1)
            }
            .frame(width: viewport.width, height: viewport.height)
            .onAppear {
                withAnimation(ScreenshotPeek.animation(reduceMotion: reduceMotion)) {
                    presented = true
                } completion: {
                    settled = true
                }
            }
        }
    }
}

private struct ScreenshotPeekImage: View {
    let item: ScreenshotPeek
    let displaySize: CGSize
    let settled: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.displayScale) private var displayScale
    @State private var prepared: UIImage?
    @State private var showDetail = false

    var body: some View {
        Color.clear
            .overlay { Image(uiImage: item.thumbnail).resizable().scaledToFill() }
            .overlay {
                if showDetail, let prepared {
                    Image(uiImage: prepared).resizable().scaledToFill().transition(.opacity)
                }
            }
            .onChange(of: settled && item.expanded && prepared != nil) { _, ready in
                if ready { withAnimation(.easeOut(duration: 0.10)) { showDetail = true } }
            }
            .task(id: displaySize) {
                let pixels = CGSize(width: displaySize.width * displayScale, height: displaySize.height * displayScale)
                let image = await ScreenshotPeek.loadImage(taskID: item.taskID, container: context.container, size: pixels)
                if !Task.isCancelled, let image { prepared = image }
            }
    }
}

nonisolated enum ScreenshotViewerLayout {
    static func shouldDismiss(_ translation: CGSize, velocity: CGSize) -> Bool {
        hypot(translation.width, translation.height) >= 60 || hypot(velocity.width, velocity.height) >= 650
    }

    static func dragProgress(_ translation: CGSize) -> CGFloat {
        min(1, hypot(translation.width, translation.height) / 120)
    }

    static func dragged(_ target: CGRect, translation: CGSize) -> CGRect {
        let distance = hypot(translation.width, translation.height)
        let inset = 0.11 * tanh(distance / 88)
        return target
            .insetBy(dx: target.width * inset, dy: target.height * inset)
            .offsetBy(dx: translation.width, dy: translation.height)
    }

    static func transform(from target: CGRect, to rect: CGRect) -> (offset: CGSize, scale: CGFloat, crop: CGSize) {
        let scale = max(rect.width / target.width, rect.height / target.height)
        let crop = CGSize(width: rect.width / scale, height: rect.height / scale)
        let offset = CGSize(width: rect.midX - target.midX, height: rect.midY - target.midY)
        return (offset, scale, crop)
    }

    static func cornerRadius(for size: CGSize) -> CGFloat {
        min(40, size.width / 5, size.height / 5)
    }

    static func fittedSize(_ image: CGSize, in viewport: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, viewport.width > 48, viewport.height > 0 else { return .zero }
        let maxWidth = viewport.width - 48
        let maxHeight = viewport.height * (image.height > 2.5 * image.width ? 0.88 : 0.70)
        // On compact surfaces the header close button needs clearance above or beside the image.
        let clearHeader = max((viewport.width - 144) / image.width, (viewport.height - 144) / image.height)
        let scale = max(0, min(maxWidth / image.width, maxHeight / image.height, clearHeader))
        return CGSize(width: image.width * scale, height: image.height * scale)
    }
}
