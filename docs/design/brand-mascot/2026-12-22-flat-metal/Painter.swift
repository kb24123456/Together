import Metal
import Foundation

struct Painter {
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState
    init(device: MTLDevice, libraryURL: URL, namespace: String = "OneTwo") throws {
        let library = try device.makeLibrary(URL: libraryURL)
        guard let queue = device.makeCommandQueue() else { fatalError("Metal command queue unavailable") }
        self.queue = queue
        let desc = MTLRenderPipelineDescriptor()
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        desc.vertexFunction = library.makeFunction(name: "\(namespace)::perform")
        desc.fragmentFunction = library.makeFunction(name: "\(namespace)::draw")
        guard desc.vertexFunction != nil, desc.fragmentFunction != nil else {
            fatalError("Unexpected shader library \(library.functionNames)")
        }
        pipeline = try device.makeRenderPipelineState(descriptor: desc)
        precondition(MemoryLayout<Frame>.stride == 8 * 16)
    }

    func encode(_ frame: Frame, into texture: MTLTexture, second: Frame? = nil) -> MTLCommandBuffer {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        let command = queue.makeCommandBuffer()!
        let encoder = command.makeRenderCommandEncoder(descriptor: pass)!
        encoder.setRenderPipelineState(pipeline)
        func draw(_ input: Frame, at origin: Double) {
            if second != nil {
                let width = Double(texture.width) / 2
                encoder.setViewport(MTLViewport(originX: origin, originY: 0, width: width,
                                                height: Double(texture.height), znear: 0, zfar: 1))
            }
            var copy = input
            encoder.setVertexBytes(&copy, length: MemoryLayout<Frame>.stride, index: 0)
            encoder.setFragmentBytes(&copy, length: MemoryLayout<Frame>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        draw(frame, at: 0)
        if let second { draw(second, at: Double(texture.width)/2) }
        encoder.endEncoding()
        return command
    }
}
