import AppKit
import Metal

// Isolated composition test. Use actual confirmation paths and notice layout,
// without launching the iOS app or manufacturing a task update.
@main
struct Header {
    // Pass simulated input through the app's actual ownership and playback
    // policies once. Only the resulting changes reach the renderer.
    static func script() -> [Reel.Cue] {
        var behavior = MascotBehaviorState()
        var owner = MascotPlaybackOwnership()
        let editor = UUID()
        let home = MascotContext(isVisible:true)
        var result: [Reel.Cue] = [(0.12,.look(-0.8,-0.38),0.45)]
        behavior.setPlaybackAllowed(true,at:0)
        behavior.updateContext(home,at:0)
        var previous = behavior.presentation(at:0)
        func sample(_ t: Double) {
            let current = behavior.presentation(at:t)
            guard current.isPlaying, previous != current else { return }
            defer { previous = current }
            let time = Float(t)
            if current.feedback?.kind == .celebrate {
                result.append((time,.celebrate,0.18))
                let deadline = behavior.nextDeadline(after:t)!
                result.append((Float(deadline)-0.3,.rest,0.3))
                return
            }
            switch current.staticPose {
            case .idle: result.append((time,.rest,0.38))
            case .holding:
                let duration: Float = previous.staticPose == .holding ? 0.17 : 0.37
                result.append((time,current.isTyping ? .write : .hold,duration))
            case .concerned: result.append((time,.overdue,0.25))
            case .thinking: result.append((time,.think,0.36))
            }
        }
        precondition(owner.beginEditing(id:editor))
        behavior.updateContext(MascotContext(isVisible:true,isEditing:true),at:1.4)
        sample(1.4)
        precondition(owner.arriveAtEditor(id:editor))
        for t in [1.95,2.36,2.73,3.25,3.75,4.02,4.65] {
            precondition(owner.acceptsInput(from:.editor(editor)))
            behavior.recordTextInput(at:t)
            sample(t)
        }
        let pause = behavior.nextDeadline(after:4.65)!
        precondition(behavior.presentation(at:pause-0.001).isTyping)
        sample(pause)
        precondition(!previous.isTyping && previous.staticPose == .holding)
        precondition(owner.beginReturn(id:editor))
        precondition(!owner.acceptsInput(from:.editor(editor)))
        behavior.updateContext(home,at:6.32)
        sample(6.32)
        precondition(owner.finishEditing(id:editor))
        behavior.updateContext(MascotContext(isVisible:true,hasOverdueTasks:true),at:11.50)
        sample(11.50)
        behavior.updateContext(home,at:13.15)
        precondition(behavior.requestFeedback(.celebrate,at:13.15))
        sample(13.15)
        precondition(!behavior.requestFeedback(.celebrate,at:13.55))
        return result
    }
    static func panel(_ capture: Capture, _ t: Double, _ cues: [Reel.Cue], dark: Bool, y: CGFloat) {
        let ease = MascotConfirmationMotion.smooth
        let detail = ease((t-1.40)/0.5) - ease((t-6.32)/0.5)
        let expand = ease((t-7.14)/0.32) - ease((t-10.60)/0.32)
        let title = (1-ease((t-7.12)/0.15)+ease((t-10.78)/0.15))
        let ink = dark ? NSColor.white : NSColor.black
        let paper = dark ? NSColor(white:0.082,alpha:1) : .white
        paper.setFill()
        NSRect(x:0,y:y-60,width:390,height:120).fill()
        func text(_ title:String, size:CGFloat, alpha:CGFloat, color:NSColor, at x:CGFloat) {
            let label = NSAttributedString(string:title,attributes:[
                .font:NSFont.systemFont(ofSize:size,weight:size==17 ? .semibold : .medium),
                .foregroundColor:color.withAlphaComponent(alpha)])
            label.draw(at:NSPoint(x:x-label.size().width/2,y:y-label.size().height/2))
        }
        func stroke(_ points:[CGPoint], x:CGFloat, width:CGFloat, color:NSColor) {
            let path = NSBezierPath()
            for (i,p) in points.enumerated() {
                let point = CGPoint(x:x+p.x,y:y-p.y)
                if i == 0 { path.move(to:point) } else { path.line(to:point) }
            }
            color.setStroke()
            path.lineCapStyle = .round; path.lineJoinStyle = .round
            path.lineWidth = width
            path.stroke()
        }
        let home = title*(1-ease(detail/0.45))
        let editor = ease((detail-0.55)/0.45)
        text("待办",size:17,alpha:home,color:ink,at:195)
        text("任务详情",size:17,alpha:editor,color:ink,at:173)
        for i in [-1.0,1.0] {
            stroke([CGPoint(x:-10,y:3*i),CGPoint(x:i<0 ? 10 : 2,y:3*i)],x:36,width:2,
                   color:ink.withAlphaComponent(home))
            stroke([CGPoint(x:-6,y:i*6),CGPoint(x:6,y:-i*6)],x:36,width:2,
                   color:ink.withAlphaComponent(editor))
        }
        stroke([CGPoint(x:-7,y:0),CGPoint(x:-2,y:5),CGPoint(x:8,y:-6)],x:354,width:2.2,
               color:ink.withAlphaComponent(editor))
        let diameter = 40-10*detail
        let center = 354-121*detail
        if expand == 0 {
            let size = diameter*512/368
            let motion = Reel.resolve(.expressive,time:Float(t),cues:cues)
            let frame = motion.frame(at:Float(t),size:capture.side,dark:dark)
            let img = NSImage(cgImage:capture.image(capture.render(frame)),size:NSSize(width:size,height:size))
            img.draw(in:NSRect(x:center-size/2,y:y-size*272/512,width:size,height:size))
            return
        }
        let message = "已更新标题、备注"
        let textWidth = ceil((message as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:15,weight:.medium)]).width)
        let start = CGRect(x:center-20,y:y-20,width:40,height:40)
        let dest = MascotNoticeGeometry.expanded(from:start,in:CGRect(x:0,y:0,width:390,height:120),
                                                 safeInsets:16,contentWidth:textWidth+68)
        let x = start.minX+(dest.minX-start.minX)*expand
        let body = NSRect(x:x,y:y-20,width:40+expand*(dest.width-40),height:40)
        let surface = NSBezierPath(roundedRect:body,xRadius:20,yRadius:20)
        let ball = dark ? NSColor(srgbRed:0.939,green:0.939,blue:0.942,alpha:1)
                        : NSColor(srgbRed:0.048,green:0.048,blue:0.054,alpha:1)
        ball.setFill()
        surface.fill()
        let pose = t<10.06 ? MascotConfirmationMotion.entering(at:t-7.46)
                           : MascotConfirmationMotion.restoring(at:t-10.06)
        let eye = dark ? NSColor(white:0.106,alpha:1) : .white
        for line in [pose.main,pose.secondary] {
            stroke(line.map { CGPoint(x:$0.x,y:$0.y-20) },x:x,width:3.2,
                   color:eye.withAlphaComponent(line.count == 2 ? pose.secondaryOpacity : 1))
        }
        NSGraphicsContext.saveGraphicsState()
        surface.addClip()
        text(message,size:15,alpha:ease((expand-0.64)/0.36),color:eye,at:x+48+textWidth/2)
        NSGraphicsContext.restoreGraphicsState()
    }

    static func caption(_ t: Double) {
        let steps = [(0.0,"首页"),(1.4,"打开详情"),(1.95,"输入"),(5.55,"停笔"),
                     (6.32,"返回"),(7.14,"修改成功"),(11.50,"出现逾期"),(13.15,"完成")]
        let index = steps.lastIndex { t >= $0.0 }!
        NSColor(white:0.96,alpha:1).setFill()
        NSRect(x:0,y:240,width:390,height:42).fill()
        let font = NSFont.systemFont(ofSize:11,weight:.medium)
        let labels = steps.enumerated().map { i, item in
            NSAttributedString(string:item.1,attributes:[.font:font,
                .foregroundColor:NSColor(white:i == index ? 0.05 : 0.42,alpha:1)])
        }
        let gap = (358 - labels.reduce(0) { $0 + $1.size().width }) / CGFloat(labels.count-1)
        var x: CGFloat = 16
        for (i,label) in labels.enumerated() {
            let size = label.size()
            label.draw(at:NSPoint(x:x,y:262-size.height/2))
            if i == index {
                NSColor(srgbRed:1,green:0.365,blue:0.29,alpha:1).setFill()
                NSBezierPath(roundedRect:NSRect(x:x,y:249,width:size.width,height:2),xRadius:1,yRadius:1).fill()
            }
            x += size.width+gap
        }
    }

    static func main() throws {
        let args = CommandLine.arguments
        let painter = try Painter(device:MTLCreateSystemDefaultDevice()!,libraryURL:URL(fileURLWithPath:args[1]))
        let capture = Capture(painter:painter,side:256)
        let folder = URL(fileURLWithPath:args[2])
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let cues = script()
        print("Header events",cues)
        for i in 0..<468 {
            try autoreleasepool {
                let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1170,pixelsHigh:846,bitsPerSample:8,
                            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
                NSGraphicsContext.saveGraphicsState()
                let ctx = NSGraphicsContext(bitmapImageRep:rep)!
                NSGraphicsContext.current = ctx
                ctx.cgContext.scaleBy(x:3,y:3)
                ctx.imageInterpolation = .high
                caption(Double(i)/30)
                panel(capture, Double(i)/30, cues, dark:false, y:180)
                panel(capture, Double(i)/30, cues, dark:true, y:60)
                NSGraphicsContext.restoreGraphicsState()
                try rep.representation(using:.png,properties:[:])!.write(
                    to:folder.appendingPathComponent(String(format:"frame-%05d.png",i)))
            }
        }
    }
}
