import Metal
import Foundation

@main
struct Export {
    static func main() throws {
        let args = CommandLine.arguments
        precondition(args.count >= 5, "Export library output size frameStep [a|b|c|c2] [light|dark] [plain|story]")
        guard let device = MTLCreateSystemDefaultDevice() else { fatalError("Metal unavailable") }
        let painter = try Painter(device:device,libraryURL:URL(fileURLWithPath:args[1]))
        let size = Int(args[3])!
        let capture = Capture(painter:painter,side:size)
        print(device.name, size)
        for study in Study.allCases where args.count < 6 || args[5] == study.name {
            for dark in [false,true] {
                let theme = dark ? "dark" : "light"
                if args.count > 6 && args[6] != theme { continue }
                let story = args.last == "story"
                let label = story ? "story" : args.last == "plain" ? "plain" : study.name
                let cues = story ? Reel.story : Reel.sequence
                let dir = URL(fileURLWithPath:args[2]).appendingPathComponent("\(label)-\(theme)")
                try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
                for index in stride(from:0,to:story ? Reel.storyCount : Reel.count,by:Int(args[4])!) {
                    autoreleasepool {
                        let t = Float(index)/Float(Reel.fps)
                        var frame = Reel.resolve(study,time:t,cues:cues).frame(at:t,size:size,dark:dark)
                        if args.last == "plain" { frame.beats.w = 0 }
                        let pixels = capture.render(frame)
                        capture.save(pixels,to:dir.appendingPathComponent(String(format:"frame-%05d.png",index)))
                    }
                }
                print("Rendered",dir.lastPathComponent)
            }
        }
    }
}
