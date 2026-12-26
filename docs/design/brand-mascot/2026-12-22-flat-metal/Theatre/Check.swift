import Foundation
import Metal

@main enum Check {
    static func require(_ ok: @autoclosure () -> Bool, _ message: @autoclosure () -> String = "",
                        line: Int = #line) {
        if !ok() {
            print("Check.swift line \(line) failed", message())
            exit(1)
        }
    }

    static func clock() {
        var clock = Playback()
        clock.setActive(true, reduced: false, at: 0)
        clock.play(.film, at: 3)
        require(clock.position(at: 7) == 120)
        clock.changeSpeed(at: 7)
        require(clock.position(at: 9) == 150)
        clock.pause(true, at: 9)
        clock.setActive(false, reduced: false, at: 30)
        clock.setActive(true, reduced: false, at: 59)
        require(clock.paused && clock.position(at: 88) == 150)
        clock.pause(false, at: 88)
        clock.setActive(false, reduced: false, at: 90)
        require(clock.position(at: 120) == 180)
        clock.setActive(true, reduced: false, at: 127)
        require(clock.position(at: 129) == 210)
        for (i, c) in Programme.chapters.enumerated() {
            let start = Programme.start(i)
            require(c.poster >= 0 && c.poster < c.length)
            clock.play(.single(i), at: 0)
            require(clock.position(at: 0) == Float(start))
            require(clock.finished(at: 44))
            require(clock.position(at: 44) == Float(start+c.length-1))
            clock.pause(true, at: 44)
            clock.pause(false, at: 46)
            require(clock.position(at: 46) == Float(start))
            clock.setActive(true, reduced: true, at: 48)
            require(!clock.advancing && clock.position(at: 123) == Float(start+c.poster))
            clock.setActive(true, reduced: false, at: 130)
        }
        clock.play(.duet, at: 140)
        require(clock.position(at: 142) == 30)
        clock.setActive(true, reduced: true, at: 143)
        require(clock.position(at: 145) == Float(Programme.duetPoster))
        clock.setActive(true, reduced: false, at: 146)
        clock.play(.pet, at: 156)
        require(clock.time(at: 157) == 1 && !clock.finished(at: 676))
    }

    static func render(_ capture: Capture, _ frame: Frame, minEdge: inout Int,
                       tag: String, covered: Bool = false) {
        let pixels = capture.render(frame)
        let size = capture.side
        let dark = frame.canvas.y > 0
        var edge = size
        var visible = 0, contrast = 0
        pixels.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            for y in 0..<size {
                for x in 0..<size {
                    let i = (y*size+x)*4
                    if bytes[i+3] == 0 { continue }
                    edge = min(edge,x,y,size-x-1,size-y-1)
                    visible += 1
                    if x>size/7 && x<6*size/7 && y>size/6 && y<7*size/10 && bytes[i+3]>240 &&
                        (dark ? max(bytes[i],bytes[i+2])<128 : min(bytes[i],bytes[i+2])>149) {
                        contrast += 1
                    }
                }
            }
        }
        minEdge = min(minEdge,edge)
        require(edge > 0, "Clipped at \(size) \(tag)")
        require(visible > size*size/5 && visible < size*size*2/3, "Coverage at \(size) \(tag)")
        require(covered || contrast >= 2, "Check contrast at \(size) \(tag)")
    }

    // Compare both sides of changes at the *same* time. Every visible channel
    // should be continuous when a drag is redirected, including during a nap.
    static func interaction(_ painter: Painter) {
        let capture = Capture(painter: painter, side: 126)
        var pet = Pet()
        var edge = 126, changes = 0
        for i in 0..<1800 {
            let t = Float(i)/90
            let p = SIMD2<Float>(1.36*sin(t*21), 1.81*cos(t*12))
            var change = true
            let before = pet.frame(at: t, size: 126, dark: false, detail: true)
            switch i {
            case 0...90: pet.hover(p, at: t)
            case 91...149: pet.touch(p, at: t)
            case 150: pet.release(at: t)
            case 151...185: pet.hover(p, at: t)
            case 842...926: pet.touch(p, at: t)
            case 927: pet.release(at: t)
            case 930...1799:
                if i % 11 == 3 { pet.release(at: t) }
                else if i % 11 < 3 { pet.touch(p, at: t) }
                else { pet.hover(p, at: t) }
            default: change = false
            }
            let after = pet.frame(at: t, size: 126, dark: false, detail: true)
            if change {
                require(capture.render(before) == capture.render(after), "Interaction jump at \(i)")
                changes += 1
            }
            render(capture, after, minEdge: &edge, tag: "touch \(i)")
        }
        print("Interaction 1800 frames, \(changes) continuous input events. Margin", edge)
    }

    // Releasing immediately after a wake-up must not stack two upward leaps.
    static func waking(_ painter: Painter) {
        let small = Capture(painter: painter, side: 84)
        var edge = 84
        for k in 0..<8 {
            let a = Float(k) * .pi / 4
            let p = SIMD2(cos(a), sin(a))
            var pet = Pet()
            pet.touch(p, at: 7.8)
            pet.touch(-p*2, at: 7.82)
            pet.release(at: 7.85)
            pet.hover(p, at: 7.87)
            for i in 0..<48 {
                let t = 7.87 + Float(i)/60
                let f = pet.frame(at: t, size: 84, dark: false, detail: true)
                render(small, f, minEdge: &edge, tag: "wake \(k) / \(i)")
            }
        }
        print("Wake-up 384 frames. Margin", edge)
    }

    // The live split screen must match the two separately exported halves.
    static func duet(_ painter: Painter) {
        var checked = 0
        for side in [84,167] {
            let capture = Capture(painter: painter, side: side)
            let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                width: 2*side, height: side, mipmapped: false)
            spec.usage = [.renderTarget]
            spec.storageMode = .shared
            let texture = painter.queue.device.makeTexture(descriptor: spec)!
            var bytes = Data(count: side*side*4)
            for i in 0..<Programme.duetFrames {
                let t = Float(i), detail = side == 167
                let left = Programme.duet(t, size: side, right: false, detail: detail)
                let right = Programme.duet(t, size: side, right: true, detail: detail)
                var live = right
                live.beats.z = Float(side)
                let command = painter.encode(left, into: texture, second: live)
                command.commit()
                command.waitUntilCompleted()
                require(command.error == nil)
                for (index, frame) in [left,right].enumerated() {
                    bytes.withUnsafeMutableBytes { ptr in
                        texture.getBytes(ptr.baseAddress!, bytesPerRow: side*4,
                            from: MTLRegionMake2D(side*index,0,side,side), mipmapLevel: 0)
                    }
                    require(bytes == capture.render(frame), "Mirror mismatch at \(i), side \(index)")
                }
                checked += 1
            }
        }
        print("Mirror \(checked) matching pairs")
    }

    static func main() throws {
        clock()
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let painter = try Painter(device: MTLCreateSystemDefaultDevice()!, libraryURL: url, namespace: "Theatre")
        var count = 0
        for size in [84,111,126,167] {
            let capture = Capture(painter: painter, side: size)
            var edge = size
            for dark in [false,true] {
                for detail in [false,true] {
                    for i in 0..<Programme.frames {
                        let f = Programme.frame(Float(i), size: size, dark: dark, detail: detail)
                        render(capture, f, minEdge: &edge, tag: "film \(i), dark \(dark), detail \(detail)",
                               covered: (748...787).contains(i))
                        count += 1
                    }
                    let neutral = capture.render(Programme.frame(0, size: size, dark: dark, detail: detail))
                    for index in [1,2,3,6,7] {
                        let n = Float(Programme.start(index))
                        for pos in [n-1,n] {
                            let f = Programme.frame(pos, size: size, dark: dark, detail: detail)
                            require(capture.render(f) == neutral, "Chapter boundary at \(pos)")
                        }
                    }
                }
            }
            print("Canvas", size, "margin", edge)
        }
        print("Film \(count) frames")
        interaction(painter)
        waking(painter)
        duet(try Painter(device: painter.queue.device, libraryURL: url, namespace: "Duet"))
    }
}
