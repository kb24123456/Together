import SwiftData
import SwiftUI
import UIKit

extension EnvironmentValues {
    @Entry var isScreenshotEditorPresented = false
    @Entry var taskScreenshots: [UUID: PersistentTaskScreenshot] = [:]
    @Entry var screenshotPeek: Binding<ScreenshotPeek?> = .constant(nil)
    @Entry var screenshotSummary: Binding<String> = .constant("")
    @Entry var screenshotGalleryPages: ScreenshotGalleryPages?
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

@Observable
final class ScreenshotPeek: Identifiable, Hashable {
    // Paging changes the zoom source, never the navigation identity.
    nonisolated static func == (lhs: ScreenshotPeek, rhs: ScreenshotPeek) -> Bool { lhs === rhs }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    let id = UUID()
    let ids: [UUID]
    let initialIndex: Int
    let source: ScreenshotBackdropSource
    let sourceRadius: CGFloat
    let thumbnail: UIImage
    let gallery: ScreenshotGalleryPages?
    private(set) var currentIndex: Int
    var currentID: UUID { ids[currentIndex] }
    var zoomed = false
    var paging = false
    var entry: GalleryTask? { gallery?.registry.tasks[currentID] }

    func settle(at index: Int) {
        guard ids.indices.contains(index), currentIndex != index else { return }
        currentIndex = index
        if let gallery, entry != nil, !gallery.registry.visibleIDs.contains(currentID) {
            gallery.reveal(currentID)
        }
    }

    init?(taskID: UUID, source: ScreenshotBackdropSource, radius: CGFloat, thumbnail: UIImage,
          gallery: ScreenshotGalleryPages?) {
        self.source = source
        sourceRadius = radius
        self.thumbnail = thumbnail
        self.gallery = gallery
        ids = gallery?.ids ?? [taskID]
        guard let index = ids.firstIndex(of: taskID) else { return nil }
        initialIndex = index
        currentIndex = initialIndex
    }

    // Fetch and decode at display resolution without passing a live SwiftData model across actors.
    @concurrent
    static func loadImage(taskID: UUID, container: ModelContainer, size: CGSize? = nil,
                          preserveLongImages: Bool = false) async -> UIImage? {
        guard !Task.isCancelled else { return nil }
        let context = ModelContext(container)
        var query = FetchDescriptor<PersistentTaskScreenshot>(predicate: #Predicate { $0.taskID == taskID })
        query.fetchLimit = 1
        guard let attachment = try? context.fetch(query).first, let data = attachment.image,
              !Task.isCancelled, let image = UIImage(data: data) else { return nil }
        if let size {
            guard size.width > 0, size.height > 0 else { return nil }
            let longImage = preserveLongImages && image.size.height > 2.5 * image.size.width
            if !longImage && (image.size.width > size.width || image.size.height > size.height),
               let preview = image.preparingThumbnail(of: size) { return preview }
        }
        return image.preparingForDisplay()
    }
}

struct TaskScreenshotButton: View {
    let taskID: UUID
    var size = CGSize(width: 56, height: 44)
    var radius: CGFloat = 8
    var title: String?
    @Environment(\.taskScreenshots) private var screenshots
    @Environment(\.screenshotPeek) private var selection
    @State private var thumbnailAnchor = ScreenshotBackdropSource()
    @Environment(\.screenshotGalleryPages) private var gallery
    @State private var canvasImage: UIImage?
    @Environment(\.displayScale) private var displayScale
    @Environment(\.modelContext) private var context

    var body: some View {
        if let data = screenshots[taskID]?.thumbnail,
           let thumbnail = gallery?.registry.thumbnail(data) ?? UIImage(data: data) {
            Button {
                guard selection.wrappedValue == nil, thumbnailAnchor.anchor?.window != nil else { return }
                guard let peek = ScreenshotPeek(taskID: taskID, source: thumbnailAnchor, radius: radius,
                                                thumbnail: canvasImage ?? thumbnail, gallery: gallery) else { return }
                HomeInteractionFeedback.selection()
                selection.wrappedValue = peek
            } label: {
                Image(uiImage: canvasImage ?? thumbnail).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipShape(.rect(cornerRadius: radius, style: .continuous))
                    .contentShape(Rectangle())
                    .opacity(gallery == nil && selection.wrappedValue?.currentID == taskID ? 0 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title.map { "查看截图，\($0)" } ?? "查看待办截图")
            .frame(width: size.width, height: size.height)
            .background { ScreenshotBackdropAnchor(source: thumbnailAnchor) }
            .task(id: size) {
                guard size.width > 56 else { return }
                let pixels = CGSize(width: size.width * displayScale, height: size.height * displayScale)
                if let cached = gallery?.registry.preview(for: taskID, pixels: pixels, thumbnail: data) {
                    canvasImage = cached
                    return
                }
                guard let image = await ScreenshotPeek.loadImage(taskID: taskID, container: context.container, size: pixels),
                      !Task.isCancelled else { return }
                gallery?.registry.storePreview(image, for: taskID, pixels: pixels, thumbnail: data)
                canvasImage = image
            }
            .onDisappear { canvasImage = nil }
        }
    }
}

struct ScreenshotPeekLayer: ViewModifier {
    @Binding var selection: ScreenshotPeek?
    @Environment(AppContext.self) private var appContext
    @Environment(\.scenePhase) private var phase
    @Environment(\.isScreenshotEditorPresented) private var editing
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        let hidden = phase != .active || appContext.sessionStore.isAppLocked || editing
        content
            .environment(\.screenshotPeek, $selection)
            .allowsHitTesting(selection == nil || selection?.gallery != nil)
            .accessibilityHidden(selection != nil && selection?.gallery == nil)
            .background {
                ScreenshotPresenter(selection: $selection, container: context.container)
                    .allowsHitTesting(false)
            }
            .onChange(of: hidden) { _, hidden in
                if hidden { selection = nil }
            }
    }
}
