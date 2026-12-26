import Foundation
import Metal
import ImageIO
import CoreGraphics

/// Offline tooling only. Uses the app's exact uniforms, pipeline and shaders.
struct MascotCapture {
    let painter: MascotPainter
    let texture: MTLTexture
    init(library: MTLLibrary, stage: MascotStage, side: Int) throws {
        let queue = library.device.makeCommandQueue()!
        painter = try MascotPainter(queue: queue, library: library, stage: stage)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: stage == .mirror ? side * 2 : side, height: side, mipmapped: false
        )
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        texture = library.device.makeTexture(descriptor: descriptor)!
    }

    func render(_ frame: MascotFrame, second: MascotFrame? = nil) -> Data {
        let command = painter.encode(frame, second: second, into: texture)!
        command.commit()
        command.waitUntilCompleted()
        precondition(command.status == .completed)
        var bytes = Data(count: texture.width * texture.height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            texture.getBytes(buffer.baseAddress!, bytesPerRow: texture.width * 4,
                             from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        }
        return bytes
    }

    func image(_ data: Data) -> CGImage {
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        return CGImage(width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: texture.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: info), provider: CGDataProvider(data: data as CFData)!,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    func write(_ data: Data, to url: URL) {
        let dst = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dst, image(data), nil)
        precondition(CGImageDestinationFinalize(dst))
    }
}
