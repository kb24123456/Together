import Foundation

nonisolated enum ScreenshotFilter: String, CaseIterable {
    case all, pending, completed

    var title: String {
        switch self {
        case .all: "全部"
        case .pending: "未完成"
        case .completed: "已完成"
        }
    }

    func includes(completed: Bool) -> Bool {
        self == .all || (self == .completed) == completed
    }
}

/// Each block consumes consecutive images in capture order. Sizes describe the image only.
nonisolated struct ScreenshotCanvas {
    static let gap: CGFloat = 10
    struct Block: Identifiable {
        let id: Int
        let sizes: [CGSize]
        var stacked = false
        var sideCaption = false
    }

    static func blocks(aspects: [CGFloat], width: CGFloat, minimum: CGFloat, caption: CGFloat) -> [Block] {
        guard width > 0, minimum > 0 else { return [] }
        let ratios = aspects.map { $0.isFinite && $0 > 0 ? min(3.8, max(0.45, $0)) : 1 }
        var result: [Block] = []
        var index = 0
        while index < ratios.count {
            let remaining = ratios.count - index
            let first = ratios[index]
            let pairWidth = width - gap
            // Solve for the width that makes the portrait and the two captioned neighbors equally tall.
            if remaining >= 3, first < 0.85, ratios[index + 1] >= 1, ratios[index + 2] >= 1,
               pairWidth >= minimum * 2 {
                let top = ratios[index + 1], bottom = ratios[index + 2]
                let inverseSum = 1 / top + 1 / bottom
                let ideal = (pairWidth / first - caption - gap) / (1 / first + inverseSum)
                let right = min(pairWidth - minimum, max(minimum, ideal))
                let left = pairWidth - right
                let upper = max(64, right / top), lower = max(64, right / bottom)
                let tall = upper + lower + caption + gap
                if abs(left / first - tall) < tall * 0.3 {
                    result.append(Block(id: index, sizes: [
                        CGSize(width: left, height: tall), CGSize(width: right, height: upper),
                        CGSize(width: right, height: lower)
                    ], stacked: true))
                    index += 3
                    continue
                }
            }

            // Justify rows without forcing a wide crop into a narrow cell.
            var sizes: [CGSize] = []
            for count in [3, 2] where remaining >= count && width >= minimum * CGFloat(count) + gap * CGFloat(count - 1) {
                let row = ratios[index..<(index + count)]
                let available = width - gap * CGFloat(count - 1)
                let height = available / row.reduce(0, +)
                guard height >= minimum * 0.80,
                      count < 3 || row.allSatisfy({ $0 <= 1.25 }),
                      row.allSatisfy({ $0 * height >= minimum * 0.84 }) else { continue }
                var space = available
                for (offset, ratio) in row.enumerated() {
                    let reserve = minimum * CGFloat(count - offset - 1)
                    let cell = reserve == 0 ? space : min(space - reserve, max(minimum, ratio * height))
                    sizes.append(CGSize(width: cell, height: min(height, 360)))
                    space -= cell
                }
                break
            }
            if sizes.isEmpty, first < 0.85, width >= minimum * 2 + gap {
                // A lone tall screenshot keeps its proportions with the task beside it.
                let column = min(width - gap - minimum, width * 0.56, 390 * first)
                result.append(Block(id: index, sizes: [CGSize(width: column, height: column / first)], sideCaption: true))
                index += 1
                continue
            }
            if sizes.isEmpty {
                sizes = [CGSize(width: width, height: min(390, max(80, width / first)))]
            }
            result.append(Block(id: index, sizes: sizes))
            index += sizes.count
        }
        return result
    }
}
