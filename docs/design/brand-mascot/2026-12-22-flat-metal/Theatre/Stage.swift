import SwiftUI
import MetalKit
import Observation

@Observable @MainActor
final class Projector: NSObject, MTKViewDelegate {
    // Only playback control changes (and the end of a clip) invalidate SwiftUI.
    let painter, duet: Painter
    private(set) var playback = Playback()
    @ObservationIgnored private var pet = Pet()
    @ObservationIgnored private var dark = false
    @ObservationIgnored private var detail = true
    @ObservationIgnored private weak var canvas: MTKView?
    private var now: Double { CACurrentMediaTime() }

    init(device: MTLDevice, url: URL) throws {
        painter = try Painter(device: device, libraryURL: url, namespace: "Theatre")
        duet = try Painter(device: device, libraryURL: url, namespace: "Duet")
        super.init()
    }

    func makeCanvas() -> MTKView {
        let view = MTKView(frame: .zero, device: painter.queue.device)
        view.isPaused = true
        view.colorPixelFormat = .bgra8Unorm
        view.layer?.isOpaque = false
        view.delegate = self
        canvas = view
        return view
    }

    private func refresh() {
        guard let canvas else { return }
        canvas.preferredFramesPerSecond = playback.selection == .pet ? 60 : 30
        canvas.isPaused = !playback.advancing
        canvas.enableSetNeedsDisplay = canvas.isPaused
        if playback.active && canvas.isPaused { canvas.needsDisplay = true }
    }

    func style(dark: Bool, detail: Bool) {
        self.dark = dark
        self.detail = detail
        refresh()
    }

    func configure(active: Bool, reduced: Bool) {
        if playback.active != active || playback.reduced != reduced {
            let t = now
            if reduced != playback.reduced { pet = Pet() }
            else if !active { pet.release(at: playback.time(at: t)) }
            playback.setActive(active, reduced: reduced, at: t)
        }
        refresh()
    }

    func select(_ selection: Playback.Selection) {
        pet = Pet()
        playback.play(selection, at: now)
        refresh()
    }

    func pause() {
        guard playback.selection != .pet, !playback.reduced else { return }
        playback.pause(!playback.paused, at: now)
        refresh()
    }

    func changeSpeed() {
        playback.changeSpeed(at: now)
        refresh()
    }

    func look(_ point: SIMD2<Float>?) {
        guard playback.selection == .pet, playback.active, !playback.reduced else { return }
        pet.hover(point, at: playback.time(at: now))
    }

    func press(_ point: SIMD2<Float>) {
        guard playback.selection == .pet, playback.active else { return }
        if playback.reduced && pet.held { return }
        pet.touch(point, at: playback.time(at: now))
        if playback.reduced { canvas?.needsDisplay = true }
    }

    func release() {
        guard pet.held else { return }
        pet.release(at: playback.time(at: now))
        if playback.reduced { canvas?.needsDisplay = true }
    }

    func activate() {
        if playback.selection != .pet { pause() }
        else if pet.held { release() }
        else {
            press(.zero)
            if !playback.reduced { release() }
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if playback.active && view.isPaused { view.needsDisplay = true }
    }

    func draw(in view: MTKView) {
        // A mode change may arrive before SwiftUI has resized the previous
        // drawable. Keep its last frame until we have the new aspect ratio.
        let sizeInPixels = view.drawableSize
        let aspect: CGFloat = playback.selection == .duet ? 2 : 1
        guard playback.active, abs(sizeInPixels.width - sizeInPixels.height * aspect) <= 1,
              let surface = view.currentDrawable else { return }
        let t = now
        let size = surface.texture.width
        let command: MTLCommandBuffer
        switch playback.selection {
        case .pet:
            let f = pet.frame(at: playback.time(at: t), size: size, dark: dark,
                              detail: detail, reduced: playback.reduced)
            command = painter.encode(f, into: surface.texture)
        case .duet:
            let pose = playback.position(at: t)
            let half = surface.texture.height
            let left = Programme.duet(pose, size: half, right: false, detail: detail)
            let right = Programme.duet(pose, size: half, right: true, detail: detail, origin: Float(size)/2)
            command = duet.encode(left, into: surface.texture, second: right)
        case .single, .film:
            let f = Programme.frame(playback.position(at: t), size: size, dark: dark, detail: detail)
            command = painter.encode(f, into: surface.texture)
        }
        command.present(surface)
        command.commit()
        if playback.advancing && playback.finished(at: t) {
            playback.pause(true, at: t)
            refresh()
        }
    }
}

struct Screen: NSViewRepresentable {
    let projector: Projector
    let dark, detail: Bool
    func makeNSView(context: Context) -> MTKView { projector.makeCanvas() }
    func updateNSView(_ view: MTKView, context: Context) {
        projector.style(dark: dark, detail: detail)
    }
    static func dismantleNSView(_ view: MTKView, coordinator: ()) {
        view.isPaused = true
        view.delegate = nil
    }
}
