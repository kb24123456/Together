import Foundation
import Metal

/// Exercises the production CPU and GPU paths with an off-screen render target.
/// Include an optional reference .metallib to compare the authored theatre frame by frame.
private func require(_ result: Bool, _ detail: @autoclosure () -> String = "Invalid split frame") {
    guard !result else { return }
    FileHandle.standardError.write(Data((detail() + "\n").utf8))
    exit(1)
}

@main enum Check {
    struct Measurements {
        var margin = Int.max
        var frames = 0
        var minimumContrast = Int.max

        mutating func inspect(_ data: Data, _ frame: MascotFrame, covered: Bool = false) {
            let side = Int(frame.canvas.x)
            let dark = frame.canvas.y > 0
            var edge = side, area = 0, contrast = 0
            data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                for y in 0..<side {
                    for x in 0..<side {
                        let i = 4 * (y * side + x)
                        guard bytes[i + 3] > 0 else { continue }
                        area += 1
                        edge = min(edge, x, y, side - x - 1, side - y - 1)
                        if x > side / 7, x < 6 * side / 7, y > side / 6, y < 7 * side / 10,
                           bytes[i+3] > 240, dark ? max(bytes[i], bytes[i+2]) < 128 : min(bytes[i], bytes[i+2]) > 149 {
                            contrast += 1
                        }
                    }
                }
            }
            let label = "\(side)px frame \(frames), moment \(frame.moment)"
            require(edge > 0, "Clipped at \(label)")
            require(area > side * side / 5 && area < side * side * 2 / 3, "Coverage at \(label)")
            margin = min(edge, margin)
            if !covered {
                require(contrast >= 2, "Check face contrast at \(label)")
                minimumContrast = min(minimumContrast, contrast)
            }
            frames += 1
        }
    }

    static func handoff(_ library: MTLLibrary) throws {
        let shot = try MascotCapture(library: library, stage: .companion, side: 512)
        let native = MascotConfirmationMotion.idle
        for dark in [false, true] {
            var motion = MascotMotion()
            motion.update(.init(), at: 0)
            let data = shot.render(motion.frame(at: 0, size: 512, dark: dark))
            let body = dark ? 239 : 12
            let eye = dark ? 27 : 255
            require(abs(Int(data[(240 * 512 + 256) * 4 + 2]) - body) <= 1, "Body fill differs")
            for (index, path) in [native.main, native.secondary].enumerated() {
                var weight = 0.0, cx = 0.0, cy = 0.0
                for y in 131...270 {
                    for x in (index == 0 ? 175...256 : 257...362) {
                        let v = Double(Int(data[(y * 512 + x) * 4 + 2]) - body) / Double(eye - body)
                        weight += v
                        cx += v * (Double(x) + 0.5 - 72) * 40 / 368
                        cy += v * (Double(y) + 0.5 - 56) * 40 / 368
                    }
                }
                let error = hypot(cx / weight - path[0].x, cy / weight - (path[0].y + path.last!.y) / 2)
                require(error < 0.05, "Eye misaligned by \(error) pt")
                print("Handoff", dark ? "dark" : "light", "eye", index, "center error (pt)", error)
            }
        }
    }

    static func companion(_ library: MTLLibrary, side: Int) throws {
        let capture = try MascotCapture(library: library, stage: .companion, side: side)
        let hold = MascotPresentation(staticPose: .holding)
        let writing = MascotPresentation(isTyping: true, staticPose: .holding)
        let concern = MascotPresentation(staticPose: .concerned)
        func cue(_ kind: MascotFeedback.Kind) -> MascotPresentation {
            MascotPresentation(feedback: .init(id: UUID(), kind: kind))
        }
        var metrics = Measurements()
        for dark in [false, true] {
            var motion = MascotMotion()
            for i in 0..<990 {
                let t = Float(i) / 30
                switch i {
                case 0:
                    motion.land(at: t)
                    motion.update(.init(), at: t)
                case 40, 178, 192: motion.update(hold, at: t)
                case 56, 76, 96, 116, 136, 156, 219: motion.update(writing, at: t)
                case 209: motion.update(hold, at: t, recoverPen: true)
                case 204, 245, 349, 422, 513, 600, 688, 772, 828, 930: motion.update(.init(), at: t)
                case 261: motion.update(concern, at: t, wipeSweat: true)
                case 358: motion.update(cue(.relief), at: t)
                case 460: motion.update(cue(.count), at: t)
                case 534: motion.update(.init(staticPose: .thinking), at: t)
                case 617: motion.update(cue(.celebrate), at: t)
                case 732: motion.update(cue(.acknowledge), at: t)
                case 790: motion.update(.init(expression: MascotIdleExpression.curious.rawValue), at: t)
                case 859: motion.update(.init(expression: MascotIdleExpression.softHappy.rawValue), at: t)
                case 940: motion.update(cue(.celebrate), at: t)
                case 959: motion.update(writing, at: t)
                case 972: motion.update(concern, at: t)
                default: break
                }
                let f = motion.frame(at: t, size: side, dark: dark)
                metrics.inspect(capture.render(f), f)
            }
        }
        print("Companion", side, metrics)
    }

    static func daily(_ library: MTLLibrary, side: Int) throws {
        let capture = try MascotCapture(library: library, stage: .companion, side: side)
        var metrics = Measurements()
        var changes = 0
        for dark in [false, true] {
            let idle = MascotIdleExpression.allCases.map { (MascotPresentation(expression: $0.rawValue), $0.duration) }
            let stories = MascotEpisode.allCases.map { (MascotPresentation(episode: $0), $0.duration) }
            for (state, duration) in idle + stories {
                var motion = MascotMotion()
                motion.update(.init(), at: -1)
                motion.update(state, at: 0)
                for frame in 0...Int(ceil(duration * 30)) {
                    let t = Float(frame) / 30
                    let sample = motion.frame(at: t, size: side, dark: dark)
                    let data = capture.render(sample)
                    let hidden = (state.expression == MascotIdleExpression.peek.rawValue && (0.32...1.29).contains(t))
                        || (state.expression == MascotIdleExpression.heart.rawValue && (0.32...1.83).contains(t))
                    metrics.inspect(data, sample, covered: hidden)
                    guard frame.isMultiple(of: 3) else { continue }
                    var cut = motion
                    let next: MascotPresentation = frame.isMultiple(of: 2)
                        ? .init(staticPose: .holding) : .init(feedback: .init(id: UUID(), kind: .count))
                    cut.update(next, at: t)
                    let handoff = cut.frame(at: t, size: side, dark: dark)
                    require(data == capture.render(handoff), "Jump during \(state), t=\(t)")
                    changes += 1
                    let midway = cut.frame(at: t + 0.087, size: side, dark: dark)
                    metrics.inspect(capture.render(midway), midway, covered: hidden)
                }
            }
        }
        print("Daily", side, metrics, "handoffs", changes)
    }

    static func homeContact(_ library: MTLLibrary, side: Int) throws {
        let capture = try MascotCapture(library: library, stage: .companion, side: side)
        var metrics = Measurements()
        var changes = 0
        for dark in [false, true] {
            var motion = MascotMotion()
            motion.update(.init(expression: MascotIdleExpression.nap.rawValue), at: 0)
            for i in 0..<960 {
                let t = 2.3 + Float(i) / 60
                let before = motion.frame(at: t, size: side, dark: dark)
                switch i {
                case 0:
                    motion.update(.init(), at: t)
                    motion.press(.zero, at: t)
                case 2, 162, 313, 420: motion.release(at: t)
                case 80...161, 250...312, 360...419, 628...702:
                    motion.press(SIMD2(1.4 * sin(13 * t), 1.7 * cos(7 * t)), at: t)
                case 318: motion.press(.zero, at: t)
                case 322: motion.release(at: t, cancelled: true)
                case 476...589:
                    motion.look(SIMD2(sin(5*t), cos(7*t)), at: t, for: 0.3)
                case 703: motion.update(.init(staticPose: .holding), at: t)
                case 747: motion.update(.init(), at: t)
                case 804...959:
                    if i.isMultiple(of: 9) { motion.release(at: t) }
                    else { motion.press(SIMD2(sin(11*t), cos(17*t)), at: t) }
                default: break
                }
                let sample = motion.frame(at: t, size: side, dark: dark)
                let data = capture.render(sample)
                if before != sample {
                    require(capture.render(before) == data, "Home contact jumps at frame \(i) / \(side)")
                    changes += 1
                }
                metrics.inspect(data, sample)
            }
        }
        print("Contact", side, metrics, "changes", changes)
    }

    static func interrupt(_ library: MTLLibrary) throws {
        let capture = try MascotCapture(library: library, stage: .companion, side: 125)
        let held = MascotPresentation(staticPose: .holding)
        let writing = MascotPresentation(isTyping: true, staticPose: .holding)
        let concern = MascotPresentation(staticPose: .concerned)
        var count = 0
        // Both samples straddle one input event at exactly the same instant.
        // The next frame may change direction, but the current pixels cannot jump.
        for dark in [false, true] {
            for step in 0..<60 {
                var motion = MascotMotion()
                let delay = Float(step + 1) / 120
                func change(_ state: MascotPresentation, _ time: Float, recover: Bool = false) {
                    let before = motion.frame(at: time, size: 125, dark: dark)
                    motion.update(state, at: time, recoverPen: recover)
                    let after = motion.frame(at: time, size: 125, dark: dark)
                    require(capture.render(before) == capture.render(after), "Jump at \(time) / step \(step)")
                    count += 1
                }
                motion.update(concern, at: 0, wipeSweat: true)
                change(held, 0.57)
                change(concern, 0.57 + delay)
                change(held, 2.1)
                change(writing, 2.1 + delay)
                change(held, 2.2 + delay)
                change(writing, 2.24 + delay)
                change(.init(), 3.1)
                change(held, 3.1 + delay, recover: true)
                change(writing, 3.2 + delay)
                change(.init(), 4.3)
                change(.init(feedback: .init(id: UUID(), kind: .celebrate)), 5)
                change(held, 5.36 + delay)
            }
        }
        print("Continuous interruptions", count)
    }

    static func stories(_ library: MTLLibrary, reference: MTLLibrary?) throws {
        let side = 167
        let film = try MascotCapture(library: library, stage: .theatre, side: side)
        let original = try reference.map { try MascotCapture(library: $0, stage: .theatre, side: side) }
        var metrics = Measurements()
        for dark in [false, true] {
            for story in MascotStory.film {
                for i in 0..<story.segment.length {
                    let f = story.frames(at: Float(i), side: side, dark: dark).0
                    let data = film.render(f)
                    metrics.inspect(data, f, covered: story == .heart && (10...49).contains(i))
                    if let original {
                        require(data == original.render(f), "Theatre differs at \(story) / \(i)")
                    }
                }
            }
        }
        print("Theatre", side, metrics)
        let duet = try MascotCapture(library: library, stage: .mirror, side: side)
        let prior = try reference.map { try MascotCapture(library: $0, stage: .mirror, side: side) }
        for i in 0..<MascotStory.mirror.segment.length {
            let (a, b) = MascotStory.mirror.frames(at: Float(i), side: side, dark: false)
            let data = duet.render(a, second: b)
            if let prior { require(data == prior.render(a, second: b), "Duet differs at \(i)") }
            // The swap spreads out from the seam. Compare symmetric outer corners.
            let right = 4 * (2 * side - 1)
            require(data[3] == 255 && data[right + 3] == 255 && data[0] != data[right], "Mirror at \(i)")
        }
        print("Mirror", MascotStory.mirror.segment.length, "frames. Reference comparison", reference != nil)
        metrics = Measurements()
        var touch = MascotTouch()
        for i in 0..<900 {
            let t = Float(i) / 60
            let before = touch.frame(at: t, size: side, dark: false)
            switch i {
            case 0...74, 520...605: touch.touch(SIMD2(1.4 * sin(13 * t), 1.7 * cos(7 * t)), at: t)
            case 75: touch.release(at: t)
            case 606: touch.cancel(at: t)
            case 720...899:
                if i % 11 == 0 { touch.release(at: t) }
                else { touch.touch(SIMD2(sin(19*t), cos(11*t)), at: t) }
            default: break
            }
            let after = touch.frame(at: t, size: side, dark: false)
            let data = film.render(after)
            if before != after { require(data == film.render(before), "Gesture jumped at \(i)") }
            metrics.inspect(data, after)
        }
        print("Touch", side, metrics)
    }

    static func main() throws {
        let args = CommandLine.arguments
        let device = MTLCreateSystemDefaultDevice()!
        let library = try device.makeLibrary(URL: URL(fileURLWithPath: args[1]))
        let ref = args.count > 2 ? try device.makeLibrary(URL: URL(fileURLWithPath: args[2])) : nil
        try handoff(library)
        for size in [84, 111, 125, 167] { try companion(library, side: size) }
        for size in [111, 167] { try daily(library, side: size) }
        for size in [111, 167] { try homeContact(library, side: size) }
        try interrupt(library)
        try stories(library, reference: ref)
    }
}
