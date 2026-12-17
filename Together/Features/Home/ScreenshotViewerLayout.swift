import CoreGraphics
import Foundation

nonisolated enum ScreenshotViewerLayout {
    static let gap: CGFloat = 16

    // A tall document starts at the top at reading width. Regular images fit in full.
    static func fittedSize(_ image: CGSize, in viewport: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, viewport.width > 0, viewport.height > 0 else { return .zero }
        let widthScale = viewport.width / image.width
        let scale = image.height > image.width * 2.5 ? widthScale : min(widthScale, viewport.height / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }

    static func aspectFill(_ image: CGSize, in rect: CGRect) -> CGRect {
        let scale = max(rect.width / image.width, rect.height / image.height)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                      width: size.width, height: size.height)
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
        fadeOnly ? 0.15 : (opening ? 0.25 : 0.23)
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

    static func summary(total: Int, pending: Int) -> String {
        "\(total) 张 · \(pending) 项未完成"
    }
}
