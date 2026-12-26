import Foundation

/// Times are authored at 30 fps. Rain, the sprout and the butterfly share one
/// continuous clock. Only the viewing controls divide that action into chapters.
enum Programme {
    struct Chapter {
        let title: String
        let length, poster, stage, offset: Int
        init(_ title: String, _ length: Int, _ poster: Int, stage: Int, offset: Int = 0) {
            self.title = title
            self.length = length
            self.poster = poster
            self.stage = stage
            self.offset = offset
        }
    }
    static let chapters = [
        Chapter("叩叩", 114, 76, stage:0),
        Chapter("漏了一拍", 144, 48, stage:1),
        Chapter("纸飞机", 126, 86, stage:2),
        Chapter("躲雨", 114, 65, stage:3),
        Chapter("开花", 108, 78, stage:3,offset:114),
        Chapter("阿嚏", 132, 101, stage:3,offset:222),
        Chapter("藏心", 108, 67, stage:4),
        Chapter("回礼", 144, 122, stage:5)
    ]
    static let duetFrames = 384
    static let duetPoster = 358
    static let frames = chapters.reduce(0) { $0+$1.length }
    static func start(_ i: Int) -> Int { chapters.prefix(i).reduce(0) { $0+$1.length } }

    static func frame(_ position: Float, size: Int, dark: Bool, detail: Bool = true) -> Frame {
        var t = min(max(0,position),Float(frames-1))
        var chapter = chapters[0]
        for item in chapters {
            if t < Float(item.length) { chapter = item; break }
            t -= Float(item.length)
        }
        return Frame(canvas:SIMD4(Float(size), dark ? 1 : 0, Float(chapter.stage), (t+Float(chapter.offset))/30),
                     gaze:.zero,follow:.zero,activity:.zero,hands:.zero,accent:.zero,clocks:.zero,
                     beats:SIMD4(0,0,0,detail ? 1 : 0))
    }

    static func duet(_ position: Float, size: Int, right: Bool, detail: Bool = true,
                     origin: Float = 0) -> Frame {
        var f = frame(0, size: size, dark: right, detail: detail)
        f.canvas.w = position / 30
        f.beats.z = origin
        return f
    }
}
