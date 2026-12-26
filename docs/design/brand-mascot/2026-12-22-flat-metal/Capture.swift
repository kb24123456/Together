import Metal
import Foundation
import CoreGraphics
import ImageIO

// GPU read-back is for the offline proof reel only.
struct Capture {
    let painter: Painter
    let target: MTLTexture
    let side: Int
    init(painter: Painter, side: Int) {
        self.painter = painter
        self.side = side
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                            width: side, height: side, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = [.renderTarget]
        target = painter.queue.device.makeTexture(descriptor: desc)!
    }
    func render(_ frame: Frame) -> Data {
        let command = painter.encode(frame, into: target)
        command.commit()
        command.waitUntilCompleted()
        if let error = command.error { fatalError("\(error)") }
        var image = Data(count:side*side*4)
        image.withUnsafeMutableBytes { ptr in
            target.getBytes(ptr.baseAddress!, bytesPerRow: side*4,
                            from: MTLRegionMake2D(0,0,side,side), mipmapLevel: 0)
        }
        return image
    }
    func image(_ pixels: Data) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        return CGImage(width: side,height: side,bitsPerComponent: 8,bitsPerPixel: 32,
                            bytesPerRow: side*4,space: space,bitmapInfo: CGBitmapInfo(rawValue: info),
                            provider: CGDataProvider(data: pixels as CFData)!,decode: nil,
                            shouldInterpolate: false,intent: .defaultIntent)!
    }
    func save(_ pixels: Data, to url: URL) {
        let dst = CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dst,image(pixels),nil)
        precondition(CGImageDestinationFinalize(dst))
    }
}
