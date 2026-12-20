import CoreGraphics
import Foundation

nonisolated enum ScreenshotViewerLayout {
    static let gap: CGFloat = 16
    static let margin: CGFloat = 12
    static let maximumRadius: CGFloat = 36

    static func viewport(in safe: CGRect, showsHeading: Bool) -> CGRect {
        let horizontal = min(margin, safe.width * 0.1)
        let vertical = min(showsHeading ? 52 : 16, safe.height * 0.15)
        return safe.insetBy(dx: horizontal, dy: vertical)
    }

    static func cornerRadius(for size: CGSize) -> CGFloat {
        max(0, min(maximumRadius, min(size.width, size.height) * 0.25))
    }

    // The weakest blur reaches the farthest. Crossfade neighboring strengths
    // before revealing the unfiltered page. Distances are in screen points.
    struct BlurBand {
        let reach: CGFloat
        let feather: CGFloat
        let intensity: CGFloat

        // When the heading limits the available space, shorten only the
        // upper fade. The row just below the heading still needs soft edges.
        func upperFeather(available: CGFloat) -> CGFloat {
            min(feather, max(20, (available - (reach - feather)).rounded()))
        }
    }

    static let blurBands = [
        BlurBand(reach: 208, feather: 108, intensity: 0.035),
        BlurBand(reach: 128, feather: 88, intensity: 0.09),
        BlurBand(reach: 72, feather: 64, intensity: 0.26)
    ]

    static func blurFrame(around picture: CGRect, clearAbove: CGFloat? = nil,
                          band: BlurBand = blurBands[0]) -> CGRect {
        let frame = picture.insetBy(dx: -band.reach, dy: -band.reach)
        guard let clearAbove, frame.minY < clearAbove else { return frame }
        let top = min(clearAbove, picture.minY)
        return CGRect(x: frame.minX, y: top, width: frame.width, height: frame.maxY - top)
    }

    static func readingFrame(in viewport: CGSize, size: CGSize, anchorY: CGFloat?) -> CGRect {
        let width = min(size.width, viewport.width)
        let height = min(size.height, viewport.height)
        let room = viewport.height - height
        // Keep compact crops near the tap. Large images use the entire reading area.
        let clearance = min(52, room / 2)
        let preferred = (anchorY ?? viewport.height / 2) - height / 2
        return CGRect(x: (viewport.width - width) / 2, y: min(room - clearance, max(clearance, preferred)),
                      width: width, height: height)
    }

    // A tall document starts at the top at reading width. Regular images fit in full.
    static func fittedSize(_ image: CGSize, in viewport: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, viewport.width > 0, viewport.height > 0 else { return .zero }
        let widthScale = viewport.width / image.width
        let scale = image.height > image.width * 2.5 ? widthScale : min(widthScale, viewport.height / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }

    static func aspectFill(_ image: CGSize, in rect: CGRect) -> CGRect {
        guard image.width > 0, image.height > 0, !rect.isEmpty else { return .zero }
        let scale = max(rect.width / image.width, rect.height / image.height)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    // The scroll view keeps its viewport and reading offset. Only its outer clip
    // and transform travel between the thumbnail crop and the reading position.
    struct Placement {
        let frame: CGRect
        let radius: CGFloat
        let scale: CGFloat
        let contentCenter: CGPoint

        init(viewport: CGSize, image: CGRect, anchorY: CGFloat? = nil,
             thumbnail: CGRect? = nil, sourceRadius: CGFloat = 0) {
            if let thumbnail, !thumbnail.isEmpty, !image.isEmpty {
                frame = thumbnail
                radius = max(0, min(sourceRadius, min(frame.width, frame.height) / 2))
                scale = aspectFill(image.size, in: frame).width / image.width
                contentCenter = CGPoint(x: frame.width / 2 + (viewport.width / 2 - image.midX) * scale,
                                        y: frame.height / 2 + (viewport.height / 2 - image.midY) * scale)
            } else {
                frame = readingFrame(in: viewport, size: image.size, anchorY: anchorY)
                radius = cornerRadius(for: frame.size)
                scale = 1
                contentCenter = CGPoint(x: frame.width / 2, y: frame.height / 2)
            }
        }
    }

    enum Drag { case page, read, dismiss }

    static func drag(velocity: CGPoint, zoom: CGFloat, offset: CGFloat, overflow: CGFloat) -> Drag {
        if zoom > 1.001 { return .read }
        if abs(velocity.x) > abs(velocity.y) { return .page }
        if velocity.y == 0 { return .read }
        if velocity.y > 0 ? offset <= 0.5 : offset >= overflow - 0.5 { return .dismiss }
        return .read
    }

    static func shouldDismiss(distance: CGFloat, speed: CGFloat) -> Bool {
        abs(distance) >= 60 || abs(speed) >= 650
    }

    static func neighbors(of index: Int, count: Int) -> ClosedRange<Int> {
        max(0, index - 1)...min(count - 1, index + 1)
    }
}

// Animation callbacks may arrive after a reversal or a system dismissal.
nonisolated struct ScreenshotTransition {
    enum Phase { case waiting, opening, reading, closing }
    private(set) var phase = Phase.waiting

    var acceptsInput: Bool { phase == .opening || phase == .reading }

    mutating func open() -> Bool {
        guard phase == .waiting else { return false }
        phase = .opening
        return true
    }

    mutating func didOpen() -> Bool {
        guard phase == .opening else { return false }
        phase = .reading
        return true
    }

    mutating func close() -> Bool {
        guard acceptsInput else { return false }
        phase = .closing
        return true
    }

    static func duration(opening: Bool, fadeOnly: Bool) -> TimeInterval {
        fadeOnly ? 0.15 : (opening ? 0.30 : 0.22)
    }
}

nonisolated struct ScreenshotHeading: Equatable {
    let title: String
    let subtitle: String

    init(added: Date, now: Date = .now, calendar: Calendar) {
        let time = String(format: "%02d:%02d 加入", calendar.component(.hour, from: added),
                          calendar.component(.minute, from: added))
        if calendar.isDate(added, inSameDayAs: now) {
            title = "今天"
            subtitle = time
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
                  calendar.isDate(added, inSameDayAs: yesterday) {
            title = "昨天"
            subtitle = time
        } else {
            let year = calendar.component(.year, from: added)
            let prefix = year == calendar.component(.year, from: now) ? "" : "\(year)年"
            title = "\(prefix)\(calendar.component(.month, from: added))月\(calendar.component(.day, from: added))日"
            let weekday = ["日", "一", "二", "三", "四", "五", "六"][calendar.component(.weekday, from: added) - 1]
            subtitle = "星期\(weekday) · \(time)"
        }
    }

    func subtitle(index: Int, count: Int) -> String {
        count > 1 ? "\(subtitle) · \(index + 1)/\(count)" : subtitle
    }
}
