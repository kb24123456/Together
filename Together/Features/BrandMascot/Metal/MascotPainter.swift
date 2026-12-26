import Metal

/// All three stages are compiled into the app's default library. Pipelines are
/// built on demand, off the main actor. A view never reads pixels back.
nonisolated enum MascotStage: String, Sendable {
    case companion = "OneTwo"
    case theatre = "Theatre"
    case mirror = "Duet"
}

nonisolated struct MascotPainter: Sendable {
    let queue: any MTLCommandQueue
    let pipeline: any MTLRenderPipelineState

    enum SetupError: Error { case unavailable, missingShader }

    init(queue: any MTLCommandQueue, library: any MTLLibrary, stage: MascotStage) throws {
        guard let vertex = library.makeFunction(name: "\(stage.rawValue)::perform"),
              let fragment = library.makeFunction(name: "\(stage.rawValue)::draw") else {
            throw SetupError.missingShader
        }
        self.queue = queue
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try queue.device.makeRenderPipelineState(descriptor: descriptor)
    }

    func encode(_ frame: MascotFrame, second: MascotFrame? = nil,
                into texture: any MTLTexture) -> (any MTLCommandBuffer)? {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let command = queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.setRenderPipelineState(pipeline)
        func draw(_ input: MascotFrame, origin: Double) {
            if second != nil {
                let width = Double(texture.width) / 2
                encoder.setViewport(MTLViewport(originX: origin, originY: 0, width: width,
                                                height: Double(texture.height), znear: 0, zfar: 1))
            }
            var uniform = input
            encoder.setVertexBytes(&uniform, length: MemoryLayout<MascotFrame>.stride, index: 0)
            encoder.setFragmentBytes(&uniform, length: MemoryLayout<MascotFrame>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        draw(frame, origin: 0)
        if let second { draw(second, origin: Double(texture.width) / 2) }
        encoder.endEncoding()
        return command
    }
}

actor MascotPipelines {
    static let shared = MascotPipelines()
    private var painters: [MascotStage: MascotPainter] = [:]
    private lazy var queue = MTLCreateSystemDefaultDevice()?.makeCommandQueue()
    private lazy var library = queue?.device.makeDefaultLibrary()

    func painter(for stage: MascotStage) throws -> MascotPainter {
        if let cached = painters[stage] { return cached }
        guard let queue, let library else { throw MascotPainter.SetupError.unavailable }
        let painter = try MascotPainter(queue: queue, library: library, stage: stage)
        painters[stage] = painter
        return painter
    }
}
