import CoreGraphics
import Foundation
import ImageIO

/// Row indices refer to the same flat task order used for paging.
nonisolated struct ScreenshotCanvas {
    static let gap: CGFloat = 16
    static let radius: CGFloat = 14
    private static let wideAspect: CGFloat = 3

    struct Day {
        let items: [(id: UUID, aspect: CGFloat)]
        var headerFits = true
    }

    struct Row: Identifiable, Equatable {
        let id: UUID
        let secondID: UUID?
        let start: Int
        let size: CGSize
        let header: Int?
        let pairedDays: Bool

        var indices: Range<Int> { start..<(start + (secondID == nil ? 1 : 2)) }
        func contains(_ taskID: UUID) -> Bool { id == taskID || secondID == taskID }
    }

    /// The index thumbnail is saved upright. Its header is enough to lay out offscreen rows.
    static func aspect(of thumbnail: Data) -> CGFloat? {
        guard let source = CGImageSourceCreateWithData(thumbnail as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0 else { return nil }
        return CGFloat(width) / CGFloat(height)
    }

    /// Fit the whole crop, using at most one display pixel per decoded pixel.
    static func fittedSize(pixels: CGSize, in slot: CGSize, displayScale: CGFloat) -> CGSize {
        guard pixels.width > 0, pixels.height > 0, pixels.width.isFinite, pixels.height.isFinite,
              slot.width > 0, slot.height > 0, displayScale > 0 else { return .zero }
        let scale = min(1 / displayScale, slot.width / pixels.width, slot.height / pixels.height)
        return CGSize(width: pixels.width * scale, height: pixels.height * scale)
    }

    static func rows(days: [Day], width: CGFloat, minimum: CGFloat) -> [Row] {
        guard width.isFinite, width > 0, minimum > 0 else { return [] }
        let column = (width - gap) / 2
        let twoColumns = column >= minimum
        func ratio(_ aspect: CGFloat) -> CGFloat {
            aspect.isFinite && aspect > 0 ? aspect : 1
        }
        func height(_ aspect: CGFloat, spanning: Bool = false) -> CGFloat {
            let available = spanning ? width : column
            return max(48, min(spanning ? 218 : 198, (available / ratio(aspect)).rounded()))
        }

        var result: [Row] = []
        var day = 0
        var start = 0
        while day < days.count {
            let group = days[day]
            // Only two complete, similarly sized one-image sections may share a row.
            if twoColumns, group.items.count == 1, group.headerFits, day + 1 < days.count,
               days[day + 1].items.count == 1, days[day + 1].headerFits {
                let left = group.items[0], right = days[day + 1].items[0]
                let a = height(left.aspect), b = height(right.aspect)
                if ratio(left.aspect) < wideAspect, ratio(right.aspect) < wideAspect,
                   min(a, b) >= max(a, b) * 0.8 {
                    result.append(Row(id: left.id, secondID: right.id, start: start,
                                      size: CGSize(width: column, height: max(a, b)),
                                      header: day, pairedDays: true))
                    day += 2
                    start += 2
                    continue
                }
            }

            var offset = 0
            while offset < group.items.count {
                let item = group.items[offset]
                let spans = !twoColumns || ratio(item.aspect) >= wideAspect
                let tileWidth = spans ? width : column
                var tileHeight = height(item.aspect, spanning: spans)
                var second: UUID?
                if !spans, offset + 1 < group.items.count {
                    let next = group.items[offset + 1]
                    if ratio(next.aspect) < wideAspect {
                        second = next.id
                        tileHeight = max(tileHeight, height(next.aspect))
                    }
                }
                result.append(Row(id: item.id, secondID: second, start: start + offset,
                                  size: CGSize(width: tileWidth, height: tileHeight),
                                  header: offset == 0 ? day : nil, pairedDays: false))
                offset += second == nil ? 1 : 2
            }
            day += 1
            start += group.items.count
        }
        return result
    }

    /// A previously leading task may move to the right column or leave this scope.
    static func anchor(for id: UUID, from previous: [Row], in rows: [Row]) -> UUID? {
        if let match = rows.first(where: { $0.contains(id) }) { return match.id }
        guard !rows.isEmpty, let index = previous.firstIndex(where: { $0.contains(id) }) else { return nil }
        // The old row number is unreliable after multiple deletions or a change of scope.
        var leading: [UUID: UUID] = [:]
        for row in rows {
            leading[row.id] = row.id
            if let second = row.secondID { leading[second] = row.id }
        }
        func survivor(_ row: Row) -> UUID? {
            leading[row.id] ?? row.secondID.flatMap { leading[$0] }
        }
        for distance in 0..<previous.count {
            if index + distance < previous.count, let next = survivor(previous[index + distance]) { return next }
            if distance > 0, index >= distance, let prior = survivor(previous[index - distance]) { return prior }
        }
        return nil
    }
}
