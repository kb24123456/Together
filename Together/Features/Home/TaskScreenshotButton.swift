import SwiftData
import SwiftUI
import UIKit

extension EnvironmentValues {
    @Entry var isScreenshotEditorPresented = false
    @Entry var taskScreenshots: [UUID: PersistentTaskScreenshot] = [:]
    @Entry var screenshotThumbnails: ScreenshotThumbnailCache?
    @Entry var screenshotPeek: Binding<ScreenshotPeek?> = .constant(nil)
    @Entry var screenshotGalleryPages: ScreenshotGalleryPages?
}

// The shortcut editor owns its blur separately from image previews.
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
    @State private var thumbnails = ScreenshotThumbnailCache()
    @Query private var attachments: [PersistentTaskScreenshot]
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .modifier(ScreenshotBackgroundBlur())
            .environment(\.screenshotThumbnails, thumbnails)
            .environment(\.taskScreenshots, Dictionary(attachments.lazy.map { ($0.taskID, $0) },
                                                       uniquingKeysWith: { first, _ in first }))
    }
}

extension UIImage {
    var screenshotMemoryCost: Int {
        guard let cgImage else { return Int(size.width * size.height * 4) }
        return cgImage.bytesPerRow * cgImage.height
    }
}

// Keep the existing gallery budget across all three thumbnail entry points.
// Key by the bytes, so replacing a store or attachment cannot return a stale image.
@MainActor
final class ScreenshotThumbnailCache {
    private let images = NSCache<NSData, UIImage>()

    init() {
        images.countLimit = 128
        images.totalCostLimit = 8 * 1024 * 1024
    }

    func thumbnail(_ data: Data) -> UIImage? {
        if let image = images.object(forKey: data as NSData) { return image }
        // A cold first appearance still needs its original, immediately tappable image.
        guard let image = UIImage(data: data) else { return nil }
        store(image, data: data)
        return image
    }

    func prepare(_ data: Data) async {
        guard !Task.isCancelled, images.object(forKey: data as NSData) == nil,
              let image = await Self.decode(data), !Task.isCancelled,
              images.object(forKey: data as NSData) == nil else { return }
        store(image, data: data)
    }

    @concurrent
    private static func decode(_ data: Data) async -> UIImage? {
        guard !Task.isCancelled else { return nil }
        return UIImage(data: data)?.preparingForDisplay()
    }

    private func store(_ image: UIImage, data: Data) {
        images.setObject(image, forKey: data as NSData, cost: data.count + image.screenshotMemoryCost)
    }
}

struct ScreenshotThumbnailPrefetch: ViewModifier {
    let ids: ArraySlice<UUID>
    @Environment(\.taskScreenshots) private var attachments
    @Environment(\.screenshotThumbnails) private var thumbnails

    func body(content: Content) -> some View {
        content.task(id: ids, priority: .utility) {
            guard let thumbnails, !attachments.isEmpty else { return }
            // One small index image at a time. Never fetch originals or pass models across actors.
            for id in ids {
                guard !Task.isCancelled else { return }
                if let data = attachments[id]?.thumbnail { await thumbnails.prepare(data) }
            }
        }
    }
}

@Observable
final class ScreenshotPeek: Identifiable {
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
    var heading: ScreenshotHeading? {
        guard let gallery, let entry else { return nil }
        return ScreenshotHeading(added: entry.task.createdAt, calendar: gallery.calendar)
    }

    var currentSource: ScreenshotBackdropSource? {
        if let tile = gallery?.registry.visibleTiles[currentID] { return tile.source }
        return currentIndex == initialIndex ? source : nil
    }

    func radius(for size: CGSize) -> CGFloat {
        gallery == nil ? sourceRadius : min(sourceRadius, min(size.width, size.height) / 6)
    }

    func settle(at index: Int) {
        guard ids.indices.contains(index), currentIndex != index else { return }
        currentIndex = index
        if let gallery, entry != nil, gallery.registry.visibleTiles[currentID] == nil {
            gallery.reveal(currentID)
        }
    }

    init?(taskID: UUID, source: ScreenshotBackdropSource, radius: CGFloat, thumbnail: UIImage,
          gallery: ScreenshotGalleryPages?) {
        self.source = source
        sourceRadius = radius
        self.thumbnail = thumbnail
        self.gallery = gallery
        ids = gallery?.content.pageIDs ?? [taskID]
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
    @Environment(\.screenshotThumbnails) private var thumbnails

    var body: some View {
        if let data = screenshots[taskID]?.thumbnail, let thumbnail = thumbnails?.thumbnail(data) {
            ScreenshotImageButton(taskID: taskID, size: size, radius: radius, title: title,
                                  data: data, thumbnail: thumbnail)
        }
    }
}

// Rows without an attachment need neither a UIKit anchor nor any preview state.
private struct ScreenshotImageButton: View {
    let taskID: UUID
    let size: CGSize
    let radius: CGFloat
    let title: String?
    let data: Data
    let thumbnail: UIImage
    @Environment(\.screenshotPeek) private var selection
    @State private var thumbnailAnchor = ScreenshotBackdropSource()
    @Environment(\.screenshotGalleryPages) private var gallery
    @State private var canvasImage: UIImage?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var displayScale
    @Environment(\.modelContext) private var context

    var body: some View {
        let pixels = CGSize(width: size.width * displayScale, height: size.height * displayScale)
        let preview = canvasImage ?? gallery?.registry.preview(for: taskID, pixels: pixels, thumbnail: data)
        Button {
            guard selection.wrappedValue == nil, thumbnailAnchor.anchor?.window != nil else { return }
            guard let peek = ScreenshotPeek(taskID: taskID, source: thumbnailAnchor, radius: radius,
                                            thumbnail: preview ?? thumbnail, gallery: gallery) else { return }
            HomeInteractionFeedback.selection()
            selection.wrappedValue = peek
        } label: {
            picture(preview: preview, thumbnail: thumbnail)
                .opacity(selection.wrappedValue?.currentID == taskID ? 0 : 1)
                .background { backdropAnchor(thumbnail: thumbnail) }
                .frame(width: size.width, height: size.height, alignment: gallery == nil ? .center : .bottom)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title.map { "查看截图，\($0)" } ?? "查看待办截图")
        .frame(width: size.width, height: size.height)
        .task(id: pixels) {
            guard let gallery else { return }
            if let cached = gallery.registry.preview(for: taskID, pixels: pixels, thumbnail: data) {
                canvasImage = cached
                return
            }
            let image = await ScreenshotPeek.loadImage(taskID: taskID, container: context.container, size: pixels)
            guard !Task.isCancelled else { return }
            if let image {
                var edge = gallery.registry.edge(for: taskID)
                if edge == nil, let cgImage = thumbnail.cgImage {
                    edge = await ScreenshotEdge.measure(cgImage)
                }
                guard !Task.isCancelled else { return }
                gallery.registry.storePreview(image, for: taskID, pixels: pixels, thumbnail: data, edge: edge ?? ScreenshotEdge())
            }
            canvasImage = image ?? thumbnail
        }
        .onDisappear { canvasImage = nil }
    }

    // The fitted image can occupy just a fraction of the tappable slot.
    @ViewBuilder private func backdropAnchor(thumbnail: UIImage) -> some View {
        let anchor = ScreenshotBackdropAnchor(source: thumbnailAnchor)
        if let gallery {
            anchor.onScrollVisibilityChange(threshold: 0.1) { visible in
                if visible {
                    gallery.registry.visibleTiles[taskID] = (thumbnailAnchor, thumbnail)
                } else if gallery.registry.visibleTiles[taskID]?.source === thumbnailAnchor {
                    gallery.registry.visibleTiles[taskID] = nil
                }
            }
        } else {
            anchor
        }
    }

    @ViewBuilder private func picture(preview: UIImage?, thumbnail: UIImage) -> some View {
        if gallery == nil {
            Image(uiImage: thumbnail).resizable().scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: radius, style: .continuous))
        } else if let image = preview {
            // The loader downsamples large crops but preserves small ones at their original resolution.
            let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
            let fit = ScreenshotCanvas.fittedSize(pixels: pixels, in: size, displayScale: displayScale)
            let shape = RoundedRectangle(cornerRadius: min(radius, min(fit.width, fit.height) / 6), style: .continuous)
            let edge = gallery?.registry.edge(for: taskID) ?? ScreenshotEdge()
            let treatment = edge.treatment(isDark: colorScheme == .dark, increasedContrast: contrast == .increased)
            Image(uiImage: image).resizable()
                .frame(width: fit.width, height: fit.height)
                .clipShape(shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(treatment.stroke), lineWidth: 0.5) }
                .shadow(color: .black.opacity(treatment.shadow), radius: treatment.shadow > 0 ? 3.5 : 0, y: 1.5)
        } else {
            // The 240px index thumbnail can't tell us whether the crop is small. Avoid a size jump.
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.quaternary)
        }
    }
}

struct ScreenshotPeekLayer: ViewModifier {
    @Binding var selection: ScreenshotPeek?
    @Environment(AppContext.self) private var appContext
    @Environment(\.scenePhase) private var phase
    @Environment(\.isScreenshotEditorPresented) private var editing
    @Environment(\.modelContext) private var context
    @Environment(\.taskScreenshots) private var attachments

    func body(content: Content) -> some View {
        let hidden = phase != .active || appContext.sessionStore.isAppLocked || editing
        let missing = selection.map { item in
            appContext.sessionStore.currentSpace == nil || attachments[item.currentID] == nil ||
                (item.gallery != nil && item.entry == nil)
        } ?? false
        content
            .environment(\.screenshotPeek, $selection)
            .allowsHitTesting(selection == nil)
            .accessibilityHidden(selection != nil)
            .background {
                ScreenshotPresenter(selection: $selection, container: context.container)
                    .allowsHitTesting(false)
            }
            .onChange(of: hidden || missing, initial: true) { _, shouldClose in
                if shouldClose { selection = nil }
            }
    }
}
