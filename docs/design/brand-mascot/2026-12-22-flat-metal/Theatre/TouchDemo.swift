import AppKit
import Metal

// Scripted input for the silent preview. Only the legend and pointer are
// composited here. The same Pet as the interactive window produces every pose.
private struct DemoInput {
    var ball = Pet()
    var point = SIMD2<Float>.zero
    var released: Float = -1
    var pressed: Float = -1
    var hovering = false

    mutating func advance(_ n: Int) {
        let t = Float(n) / 60
        hovering = false
        switch n {
        case 6...89:
            let s = Float(n-6)/83
            point = SIMD2(-0.91*cos(s*4.50), -0.39*sin(s*7.12))
            if n>76 {
                let k = Float(n-76)/14
                point = SIMD2(0.72,0.108) + SIMD2(-0.11,0.232)*k
            }
            hovering = true
        case 90...95:
            point = SIMD2(0.61,0.34)
        case 144...217:
            let s = Float(n-144)/73
            point = SIMD2(-0.25+0.62*sin(s*3.25), -0.74+s*0.30)
        case 288...387:
            let s = Float(n-288)/99
            point = SIMD2(-0.55*sin(s*19), -0.46+0.12*cos(s*19))
        case 848...887:
            let s = Float(n-848)/39
            point = SIMD2(-1.15+0.60*s*s,-0.32-0.36*s)
            hovering = true
        case 888...893:
            point = SIMD2(-0.55,-0.68)
        default:
            if ball.held {
                ball.release(at: t)
                released = t
            }
            return
        }
        if hovering { ball.hover(point, at: t) }
        else {
            if !ball.held { pressed = t }
            ball.touch(point, at: t)
        }
    }

    private func fade(_ x: Float) -> CGFloat {
        let k = CGFloat(min(1,max(0,x)))
        return k*k*(3-2*k)
    }

    func overlay(at t: Float) {
        let text: [(Float,String)] = [
            (0,"移动指针"), (1.40,"轻点一下"), (2.33,"按住，慢慢摸"), (4.72,"来回揉一揉"),
            (7.72,"停一会儿"), (14.0,"轻轻叫醒它"), (16.1,"")
        ]
        if let i = text.lastIndex(where: { $0.0 <= t }) {
            let alpha = fade((t-text[i].0)*8)*fade((text[i+1].0-t)*8)
            let label = NSAttributedString(string: text[i].1, attributes: [
                .font: NSFont.systemFont(ofSize: 34,weight: .medium),
                .foregroundColor: NSColor(white: 0.24, alpha: alpha)
            ])
            label.draw(at: CGPoint(x: (896-label.size().width)/2,y: 52))
        }
        let x = CGFloat(point.x*322)+448, y = 588-CGFloat(point.y*322)
        func circle(_ radius: CGFloat, _ opacity: CGFloat, _ stroke: CGFloat = 0) {
            let path = NSBezierPath(ovalIn: CGRect(x:x-radius,y:y-radius,width:2*radius,height:2*radius))
            let color = NSColor(srgbRed: 1,green: 0.34,blue: 0.24,alpha: opacity)
            NSColor.white.withAlphaComponent(opacity).setStroke()
            path.lineWidth = stroke+5
            path.stroke()
            color.set()
            if stroke == 0 { path.fill() }
            else { path.lineWidth = stroke; path.stroke() }
        }
        if hovering { circle(13,0.9,5) }
        if ball.held {
            let k = fade((t-pressed)/0.14)
            circle(13+7*k,0.92)
            circle(32+5*k,0.42,2.5)
        } else if t-released < 0.33 {
            let k = fade((t-released)/0.33)
            circle(23+31*k,0.77*(1-k),4-3*k)
        }
    }
}

@main
enum TouchDemo {
    @MainActor static func main() throws {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let painter = try Painter(device: MTLCreateSystemDefaultDevice()!,libraryURL: url,namespace: "Theatre")
        let capture = Capture(painter: painter,side: 896)
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 896, pixelsHigh: 1036,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bitmapFormat: [],
                                      bytesPerRow: 896*4, bitsPerPixel: 32)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        var input = DemoInput()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        defer { NSGraphicsContext.restoreGraphicsState() }
        for n in 0..<960 {
            input.advance(n)
            try autoreleasepool {
                let time = Float(n)/60
                let f = input.ball.frame(at: time,size: 896,dark: false,detail: true)
                let image = capture.image(capture.render(f))
                context.cgContext.setFillColor(CGColor(gray: 1,alpha: 1))
                context.cgContext.fill(CGRect(x:0,y:0,width:896,height:1036))
                context.cgContext.draw(image,in: CGRect(x:0,y:112,width:896,height:896))
                input.overlay(at: time)
                let frame = Data(bytesNoCopy: bitmap.bitmapData!,count:bitmap.bytesPerRow*bitmap.pixelsHigh,
                                 deallocator: .none)
                try FileHandle.standardOutput.write(contentsOf: frame)
            }
        }
    }
}
