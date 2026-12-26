import Foundation
import Metal

@main enum Artwork {
    static func main() throws {
        let args = CommandLine.arguments
        let lib = try MTLCreateSystemDefaultDevice()!.makeLibrary(URL: URL(fileURLWithPath: args[1]))
        let cap = try MascotCapture(library: lib, stage: .companion, side: 512)
        let target = URL(fileURLWithPath: args[2])
        let cues: [(String, MascotPresentation, Float)] = [
            ("Idle", .init(), 0),
            ("Holding", .init(staticPose: .holding), 1.1),
            ("Concerned", .init(staticPose: .concerned), 0.645),
            ("Thinking", .init(staticPose: .thinking), 1.12),
            ("Wink", .init(feedback: .init(id: UUID(), kind: .acknowledge)), 0.29),
            ("Happy", .init(expression: MascotIdleExpression.softHappy.rawValue), 0.61)
        ]
        for (name, state, time) in cues {
            let folder = target.appendingPathComponent("Mascot\(name).imageset")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for dark in [false, true] {
                var motion = MascotMotion()
                motion.update(state, at: 0, wipeSweat: state.staticPose == .concerned)
                let frame = motion.frame(at: time, size: 512, dark: dark)
                let file = name.lowercased() + (dark ? "-white" : "") + ".png"
                cap.write(cap.render(frame), to: folder.appendingPathComponent(file))
            }
        }
        let stories = target.appendingPathComponent("Stories")
        try FileManager.default.createDirectory(at: stories, withIntermediateDirectories: true)
        let group = #"{ "info": { "author": "xcode", "version": 1 } }"# + "\n"
        try group.write(to: stories.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
        for story in MascotStory.allCases {
            let mirror = story == .mirror
            let size = mirror ? 384 : 512
            let shot = try MascotCapture(library: lib, stage: mirror ? .mirror : .theatre, side: size)
            let folder = stories.appendingPathComponent("\(story.asset).imageset")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let darkEntry = mirror ? "" : """
            ,
                { "filename": "night.png", "idiom": "universal",
                  "appearances": [{ "appearance": "luminosity", "value": "dark" }] }
            """
            let contents = """
            {
              "images": [
                { "filename": "day.png", "idiom": "universal" }\(darkEntry)
              ],
              "info": { "author": "xcode", "version": 1 }
            }

            """
            try contents.write(to: folder.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
            for dark in [false, true] where !mirror || !dark {
                let pair = story.frames(at: Float(story.segment.poster), side: size, dark: dark)
                let url = folder.appendingPathComponent(dark ? "night.png" : "day.png")
                shot.write(shot.render(pair.0, second: pair.1), to: url)
            }
        }
    }
}
