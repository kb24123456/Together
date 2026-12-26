import Foundation
import Metal

@main enum PrintFilm {
    static func main() throws {
        let args=CommandLine.arguments
        precondition(args.count>=5,"printFilm library output side light|dark|left|right [first last step]")
        let pair = args[4]=="left" || args[4]=="right"
        let painter=try Painter(device:MTLCreateSystemDefaultDevice()!,libraryURL:URL(fileURLWithPath:args[1]),namespace:pair ? "Duet" : "Theatre")
        let size=Int(args[3])!
        let capture=Capture(painter:painter,side:size)
        let folder=URL(fileURLWithPath:args[2])
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let first = args.count>5 ? Int(args[5])! : 0
        let end = args.count>6 ? Int(args[6])! : (pair ? Programme.duetFrames : Programme.frames)
        let spacing = args.count>7 ? Int(args[7])! : 1
        for i in stride(from:first,to:end,by:spacing) {
            autoreleasepool {
                let frame = pair ? Programme.duet(Float(i),size:size,right:args[4]=="right")
                    : Programme.frame(Float(i),size:size,dark:args[4]=="dark")
                let raw=capture.render(frame)
                capture.save(raw,to:folder.appendingPathComponent(String(format:"frame-%05d.png",i)))
            }
        }
    }
}
