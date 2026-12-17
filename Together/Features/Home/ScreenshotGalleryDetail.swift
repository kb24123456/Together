import SwiftUI

struct ScreenshotGalleryDetail: View {
    let item: ScreenshotPeek
    let namespace: Namespace.ID
    let mascot: MascotPlaybackSession
    @Environment(AppContext.self) private var appContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.taskScreenshots) private var attachments
    @Environment(\.isScreenshotEditorPresented) private var editing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let gallery = item.gallery
        let id = item.currentID
        let heading = item.entry.map {
            ScreenshotHeading(added: $0.task.createdAt, calendar: gallery?.calendar ?? .current)
        }
        let detail = ScreenshotGalleryViewer(item: item)
            .background(Color(.systemBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .modifier(HomeTitleAlignment())
            .navigationBarBackButtonHidden(item.zoomed)
            .toolbar {
                HomeToolbarTitle(title: heading?.title ?? "截图",
                                 subtitle: heading?.subtitle(index: item.currentIndex, count: item.ids.count),
                                 mascot: mascot, hidden: item.zoomed)
            }
            .background {
                // The canvas may be off screen while this destination owns the query.
                if let gallery, let space = appContext.sessionStore.currentSpace?.id {
                    GalleryQuery(space: space, ids: [id]) { tasks in
                        Color.clear.onChange(of: tasks.first, initial: true) { _, entry in
                            guard item.currentID == id else { return }
                            gallery.registry.refresh(entry, for: id)
                        }
                    }
                    .id(id)
                }
            }
            .onChange(of: editing || item.entry == nil || attachments[id] == nil ||
                      appContext.sessionStore.currentSpace?.id == nil, initial: true) { _, shouldClose in
                if shouldClose { dismiss() }
            }
        if reduceMotion {
            detail.navigationTransition(.automatic)
        } else {
            detail.navigationTransition(.zoom(sourceID: id, in: namespace))
        }
    }
}
