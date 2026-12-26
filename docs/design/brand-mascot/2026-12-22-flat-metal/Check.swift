import Foundation
import Metal

@main
enum Check {
    static func interactions() {
        for study in Study.allCases {
            var lab = Live(study:study)
            lab.edit(0,writing:false)
            lab.edit(0.25,writing:true)
            lab.edit(0.66,writing:true)
            lab.advance(1.55)
            precondition(lab.mode == .writing)
            lab.advance(1.57)
            precondition(lab.mode == .hold)
            lab.respond(.celebrate,at:1.6)
            lab.respond(.celebrate,at:1.9)
            precondition(abs(lab.motion.frame(at:2.2,size:167,dark:false).clocks.z-0.6)<0.001)
            lab.advance(3.11)
            precondition(lab.mode == .idle)
            lab.respond(.celebrate,at:3.16)
            lab.advance(3.50)
            precondition(lab.mode == .response(.celebrate))
            lab.edit(3.89,writing:true)
            lab.respond(.celebrate,at:3.95)
            lab.follow(x:-1,y:0.5,at:4.0)
            lab.advance(4.68)
            precondition(lab.mode == .follow)
            lab.advance(5.01)
            precondition(lab.mode == .idle)
        }
    }

    static func replayAndDrag() {
        var lab=Live(study:.expressive)
        lab.respond(.wink,at:0)
        lab.respond(.wink,at:0.41)
        lab.advance(0.61)
        precondition(lab.mode == .response(.wink))
        lab.respond(.think,at:1.0)
        lab.respond(.think,at:1.7)
        lab.edit(1.85,writing:true)
        lab.advance(2.18)
        precondition(lab.mode == .writing)

        // Repeating the catch just after the star disappears must reset its clock,
        // even if the slower body is still returning to its neutral position.
        lab = Live(study:.expressive)
        lab.respond(.celebrate,at:0)
        lab.advance(1.5)
        lab.respond(.celebrate,at:1.86)
        precondition(lab.motion.frame(at:1.86,size:167,dark:false).clocks.z == 0)

        var drag=Motion(.expressive)
        let dt: Float = 0.0001
        func look(_ t: Float) -> SIMD2<Float> {
            let f=drag.frame(at:t,size:167,dark:false)
            return SIMD2(f.gaze.x,f.follow.x)
        }
        for i in 0..<90 {
            let t=Float(i)/30
            let before=look(t)
            let v0=(before-look(t-dt))/dt
            drag.send(.look(sin(5*t),0.5),at:t,over:0.155,tracking:true)
            precondition(look(t) == before)
            let v1=(look(t+dt)-before)/dt
            precondition(abs(v0.x-v1.x)<0.08 && abs(v0.y-v1.y)<0.08)
            if i==8 { precondition(before.y>0.35 && before.y<before.x) }
        }
    }

    static func sequence() {
        var lab = Live(study:.expressive)
        lab.playSequence(0)
        for i in 0..<Reel.count {
            let t = Float(i)/Float(Reel.fps)
            lab.advance(t)
            let a = lab.motion.frame(at:t,size:167,dark:false)
            let b = Reel.resolve(.expressive,time:t).frame(at:t,size:167,dark:false)
            precondition(a.gaze == b.gaze && a.follow == b.follow && a.hands == b.hands
                         && a.activity == b.activity && a.accent == b.accent && a.beats == b.beats
                         && a.clocks == b.clocks)
        }
        lab.advance(26)
        precondition(lab.mode == .idle)
        lab.playSequence(27)
        lab.advance(34)
        lab.select(.lively)
        precondition(lab.mode == .sequence && lab.motion.frame(at:34,size:167,dark:false).activity.y == 1)
        lab.select(.expressive)
        lab.edit(34.1,writing:true)
        lab.advance(37)
        lab.advance(51)
        precondition(lab.mode == .hold)
        lab.playSequence(52,story:true)
        lab.advance(59.15)
        let mid = lab.motion.frame(at:59.15,size:167,dark:false)
        precondition(mid.activity.z == 1 && mid.accent.w == 1)
        lab.advance(62.5)
        precondition(lab.motion.frame(at:62.5,size:167,dark:false).accent.y == 1)
        lab.advance(63.81)
        precondition(lab.mode == .idle)
    }

    // Verify both sides of the exact instant at which C's original catch takes
    // over. Equal pixels at the start of a transition alone cannot detect a snap
    // just after it. A few 8-bit levels of movement are normal within 80 μs.
    static func catchTransitions(_ painter: Painter) {
        let capture = Capture(painter:painter,side:512)
        var motion = Motion(.expressive)
        func check(_ t: Float, _ dt: Float) {
            let a = capture.render(motion.frame(at:t,size:512,dark:false))
            let b = capture.render(motion.frame(at:t+dt,size:512,dark:false))
            a.withUnsafeBytes { (x: UnsafeRawBufferPointer) in
                b.withUnsafeBytes { (y: UnsafeRawBufferPointer) in
                    for i in x.indices { precondition(abs(Int(x[i])-Int(y[i])) < 64) }
                }
            }
        }
        for action: Gesture in [.look(-1,1), .hold, .overdue, .think, .smile, .wink] {
            for age: Float in [0.22,0.41,0.57,0.75,1.0] {
                motion = Motion(.expressive)
                motion.send(.celebrate,at:0,over:0.18)
                motion.send(action,at:age,over:0.3)
                check(age,0.00004)
                motion = Motion(.expressive)
                motion.send(action,at:0,over:0.25)
                motion.send(.celebrate,at:age,over:0.18)
                check(age+0.18,-0.00008)
                check(age+0.244,-0.00008)
            }
        }
    }

    static func main() throws {
        replayAndDrag()
        interactions()
        sequence()
        let args = CommandLine.arguments
        let library = URL(fileURLWithPath: args[1])
        let output = URL(fileURLWithPath: args[2])
        let painter = try Painter(device: MTLCreateSystemDefaultDevice()!, libraryURL: library)
        catchTransitions(painter)
        let sizes = [84, 111, 126, 167]
        let interruption: [Reel.Cue] = [
            (0, .look(-0.9, 0.8), 0.46), (0.31, .hold, 0.34),
            (0.43, .write, 0.18), (0.54, .rest, 0.31),
            (0.68, .write, 0.29), (1.44, .hold, 0.22),
            (1.58, .write, 0.16), (1.86, .rest, 0.38),
            (2.29, .overdue, 0.26), (2.74, .think, 0.32),
            (2.95, .rest, 0.28), (3.32, .celebrate, 0.18),
            (3.83, .hold, 0.32), (4.46, .rest, 0.30),
            (4.79, .think, 0.18), (5.16, .overdue, 0.24)
        ]
        var checked = 0
        var handoffs = 0
        for size in sizes {
            let capture = Capture(painter: painter, side: size)
            var least = size, minInk = Int.max
            for study in Study.allCases {
                for dark in [false, true] {
                    var scenes = [("sequence", Reel.count, Reel.sequence), ("interruption", 165, interruption)]
                    if study == .expressive { scenes.append(("story", Reel.storyCount, Reel.story)) }
                    for (label, length, cues) in scenes {
                        let dir = output.appendingPathComponent("\(size)/\(label)/\(study.name)-\(dark ? "dark" : "light")")
                        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        var motion = Motion(study)
                        var index = 0
                        for i in 0..<length {
                            let t = Float(i)/30
                            while index < cues.count, cues[index].time <= t {
                                let event = cues[index]
                                let old = motion.frame(at:event.time,size:size,dark:dark)
                                motion.send(event.action,at:event.time,over:event.duration)
                                let new = motion.frame(at:event.time,size:size,dark:dark)
                                precondition(old.gaze == new.gaze && old.follow == new.follow
                                             && old.activity == new.activity && old.hands == new.hands
                                             && old.accent.x == new.accent.x && old.accent.y == new.accent.y)
                                precondition(capture.render(old) == capture.render(new),
                                             "Discontinuous handoff: \(size) \(label) \(study) \(event)")
                                handoffs += 1
                                index += 1
                            }
                            let frame = motion.frame(at:t,size:size,dark:dark)
                            let image = capture.render(frame)
                            let tag = "\(label) \(size) \(study) dark=\(dark) #\(i)"
                            var ink = 0
                            image.withUnsafeBytes { (pixels: UnsafeRawBufferPointer) in
                                for y in 0..<size {
                                    for x in 0..<size {
                                        let k = 4*(size*y+x)
                                        if pixels[k+3] == 0 { continue }
                                        least = min(least,x,size-1-x,y,size-1-y)
                                        let red = pixels[k+2], blue = pixels[k]
                                        if y>size/6 && y<size*2/3 && x>size/5 && x<size*4/5 &&
                                            pixels[k+3]>245 && (dark ? max(red,blue)<140 : min(red,blue)>140) {
                                            ink += 1
                                        }
                                    }
                                }
                            }
                            minInk = min(minInk,ink)
                            precondition(least > 0, "Clipping: \(tag)")
                            precondition(ink >= 2, "Face not readable: \(tag)")
                            checked += 1
                            if [24,53,134,197,225,315,414,529,594,720,725,736].contains(i)
                                || (label == "interruption" && size == 167 && study == .expressive) {
                                capture.save(image, to:dir.appendingPathComponent(String(format:"frame-%05d.png",i)))
                            }
                        }
                    }
                }
            }
            print("canvas",size,"minimum margin",least,"minimum inner contrasting pixels",minInk)
        }
        print("Checked",checked,"frames and",handoffs,"handoffs")
    }
}
