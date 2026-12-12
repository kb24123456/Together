import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ImageIO

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let provider = (extensionContext?.inputItems as? [NSExtensionItem])?
            .flatMap { $0.attachments ?? [] }.first { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        let host = UIHostingController(rootView: ScreenshotShareView(provider: provider) { [weak self] saved in
            if saved {
                self?.extensionContext?.completeRequest(returningItems: nil)
            } else {
                self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
            }
        })
        addChild(host)
        view.addSubview(host.view)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.didMove(toParent: self)
    }
}

private nonisolated enum SharedImageReader {
    static func load(_ provider: NSItemProvider) async throws -> ScreenshotImage {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, error in
                do {
                    if let error { throw error }
                    guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    func jpeg(maxPixels: Int) throws -> Data {
                        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                       kCGImageSourceCreateThumbnailWithTransform: true,
                                                       kCGImageSourceThumbnailMaxPixelSize: maxPixels]
                        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                              let data = UIImage(cgImage: cg).jpegData(compressionQuality: 0.93)
                        else { throw CocoaError(.fileReadCorruptFile) }
                        return data
                    }
                    continuation.resume(returning: try ScreenshotImage(image: jpeg(maxPixels: 4096), thumbnail: jpeg(maxPixels: 240)))
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
}

private struct ScreenshotShareView: View {
    let provider: NSItemProvider?
    let finish: (Bool) -> Void
    @State private var id = UUID()
    @State private var attachment: ScreenshotImage?
    @State private var fields = ScreenshotFields()
    @State private var saving = false
    @State private var recognizing = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let attachment, let image = UIImage(data: attachment.thumbnail) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 200)
                            .accessibilityLabel("裁剪后的截图")
                        Text(fields.title).font(.headline)
                        if let notes = fields.notes { Text(notes) }
                        if let time = fields.time { Text(time, style: .time) }
                        if recognizing { Text("正在识别，可直接保存图片").font(.footnote).foregroundStyle(.secondary) }
                    } else if errorMessage == nil { ProgressView("正在读取截图") }
                    if let errorMessage { Text(errorMessage).foregroundStyle(.secondary) }
                }.padding()
            }
            .navigationTitle("截图待办").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { finish(false) }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加到今天", action: save).disabled(attachment == nil || saving)
                }
            }
        }.interactiveDismissDisabled(saving)
        .task { await prepare() }
    }

    private func prepare() async {
        do {
            guard let provider else { throw CocoaError(.fileReadUnknown) }
            let value = try await SharedImageReader.load(provider)
            try Task.checkCancellation()
            attachment = value
            guard let image = UIImage(data: value.image) else { return }
            recognizing = true
            defer { recognizing = false }
            let suggestion = await ScreenshotFields.suggested(in: image)
            if !Task.isCancelled, !saving { fields = suggestion }
        } catch {
            errorMessage = "无法读取这张图片，请重新分享。"
        }
    }

    private func save() {
        guard let attachment, !saving else { return }
        saving = true
        let receipt = SharedScreenshot(id: id, date: .now, fields: fields, attachment: attachment)
        Task {
            do {
                try await Task.detached { try receipt.enqueue(in: SharedScreenshot.inbox()) }.value
                finish(true)
            } catch {
                saving = false
                errorMessage = "截图保存失败，请重试。"
            }
        }
    }
}
