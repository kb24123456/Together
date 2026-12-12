import CoreGraphics
import Foundation

/// Only recognition belongs to a particular crop. Explicit edits belong to the capture.
nonisolated struct ScreenshotCaptureDraft {
    private(set) var selection = ScreenshotCrop.full
    private(set) var suggestion: ScreenshotFields?
    var editedTitle: String?
    var editedTime: Date?

    var fields: ScreenshotFields {
        var result = suggestion ?? ScreenshotFields()
        if let editedTitle { result.title = editedTitle }
        if let editedTime { result.time = editedTime }
        return result
    }

    mutating func select(_ rect: CGRect) {
        guard rect != selection else { return }
        selection = rect
        suggestion = nil
    }

    mutating func accept(_ fields: ScreenshotFields, for rect: CGRect) {
        guard rect == selection else { return }
        suggestion = fields
    }
}

nonisolated enum ScreenshotCrop: CaseIterable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left, move

    static let full = CGRect(x: 0, y: 0, width: 1, height: 1)

    var anchor: CGPoint {
        switch self {
        case .topLeft: CGPoint(x: 0, y: 0)
        case .top: CGPoint(x: 0.5, y: 0)
        case .topRight: CGPoint(x: 1, y: 0)
        case .right: CGPoint(x: 1, y: 0.5)
        case .bottomRight: CGPoint(x: 1, y: 1)
        case .bottom: CGPoint(x: 0.5, y: 1)
        case .bottomLeft: CGPoint(x: 0, y: 1)
        case .left: CGPoint(x: 0, y: 0.5)
        case .move: CGPoint(x: 0.5, y: 0.5)
        }
    }

    func point(in rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + rect.width * anchor.x, y: rect.minY + rect.height * anchor.y)
    }

    // Partition overlapping touch targets for narrow crops. The entire edge is draggable.
    static func target(at point: CGPoint, in rect: CGRect) -> Self? {
        guard rect.insetBy(dx: -22, dy: -22).contains(point) else { return nil }
        func axis(_ distance: CGFloat, _ length: CGFloat) -> CGFloat {
            let reach = min(22, length / 3)
            if distance < reach { return 0 }
            if distance > length - reach { return 1 }
            return 0.5
        }
        let anchor = CGPoint(x: axis(point.x - rect.minX, rect.width),
                             y: axis(point.y - rect.minY, rect.height))
        return allCases.first { $0.anchor == anchor }
    }

    func applying(_ delta: CGSize, to selection: CGRect) -> CGRect {
        if self == .move {
            return CGRect(x: min(1 - selection.width, max(0, selection.minX + delta.width)),
                          y: min(1 - selection.height, max(0, selection.minY + delta.height)),
                          width: selection.width, height: selection.height)
        }
        let minimum = 0.04
        let left = anchor.x == 0 ? min(selection.maxX - minimum, max(0, selection.minX + delta.width)) : selection.minX
        let right = anchor.x == 1 ? max(selection.minX + minimum, min(1, selection.maxX + delta.width)) : selection.maxX
        let top = anchor.y == 0 ? min(selection.maxY - minimum, max(0, selection.minY + delta.height)) : selection.minY
        let bottom = anchor.y == 1 ? max(selection.minY + minimum, min(1, selection.maxY + delta.height)) : selection.maxY
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
}
