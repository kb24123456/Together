import SwiftUI

/// The blank space above row zero puts its center on the fixed colon at offset zero.
/// Snap the viewport origin to whole rows, independent of the number of visible rows.
nonisolated struct TaskTimeWheelLayout {
    static let defaultDigitSize: CGFloat = 58
    static let radiansPerRow: CGFloat = .pi * 24 / 180
    let pitch: CGFloat
    let inset: CGFloat
    let count: Int
    var height: CGFloat { 2 * inset + pitch }

    init(size: CGFloat, count: Int) {
        pitch = max(44, (size * 50 / Self.defaultDigitSize).rounded())
        inset = (pitch * 1.95).rounded()
        self.count = count
    }

    static func columnWidth(availableWidth: CGFloat, size: CGFloat) -> CGFloat {
        let preferredWidth = min(availableWidth * 0.45, size * 130 / defaultDigitSize)
        return min(availableWidth / 2, max(size * 1.64, preferredWidth))
    }

    static func dotDiameter(size: CGFloat) -> CGFloat {
        size * 7 / defaultDigitSize
    }

    /// A height detent excludes the system's bottom inset. Keep the readout at
    /// the center of the whole sheet, with the unset hint clear of the safe area.
    static func verticalPadding(
        bottomInset: CGFloat, hintHeight: CGFloat, compact: Bool
    ) -> (top: CGFloat, bottom: CGFloat) {
        let top = max(compact ? 32 : 48, bottomInset + hintHeight)
        return (top, top - bottomInset)
    }

    func row(at offset: CGFloat) -> Int {
        min(max(0, count - 1), max(0, Int((offset / pitch).rounded())))
    }

    func offset(for row: Int) -> CGFloat { CGFloat(row) * pitch }

    /// Project the row centers onto a cylinder. Continue along the tangent
    /// through the edge fade so rows never reverse direction behind the wheel.
    static func visualOffset(rows: CGFloat, pitch: CGFloat) -> CGFloat {
        let distance = min(abs(rows), 3.75)
        let angle = min(distance, 3) * radiansPerRow
        let projected = sin(angle) / radiansPerRow + max(0, distance - 3) * cos(angle)
        return (rows < 0 ? -1 : 1) * pitch * (projected - distance)
    }

    func tappedRow(at y: CGFloat, centeredOn center: Int) -> Int? {
        guard (0...height).contains(y) else { return nil }
        let distance = y - height / 2
        let delta = (0...3).min { lhs, rhs in
            func error(_ step: Int) -> CGFloat {
                let projected = offset(for: step) + Self.visualOffset(rows: CGFloat(step), pitch: pitch)
                return abs(projected - abs(distance))
            }
            return error(lhs) < error(rhs)
        } ?? 0
        let index = center + (distance < 0 ? -delta : delta)
        return (0..<count).contains(index) ? index : nil
    }
}

extension TaskTimeWheelLayout: ScrollTargetBehavior {
    nonisolated func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.y = offset(for: row(at: target.rect.minY))
        target.anchor = .top
    }
}

/// Distance is in rows. These transforms affect only drawing, never snap positions.
nonisolated struct TaskTimeWheelDepth {
    let scale: CGFloat
    let verticalScale: CGFloat
    let opacity: Double
    let blur: CGFloat
    let offset: CGFloat

    init(rows: CGFloat, pitch: CGFloat, reduceMotion: Bool, highContrast: Bool, reduceTransparency: Bool) {
        let distance = min(abs(rows), 3)
        func transition(from start: CGFloat) -> CGFloat {
            let t = min(1, max(0, distance - start))
            return t * t * (3 - 2 * t)
        }
        let near = transition(from: 0)
        let middle = transition(from: 1)
        let far = transition(from: 2)
        // Keep the columns visually stable. The cylinder foreshortens height only.
        if reduceMotion {
            scale = 1 - 0.2 * (near + middle + far)
            verticalScale = scale
        } else {
            scale = 1 - 0.10 * near - 0.06 * middle - 0.04 * far
            verticalScale = scale * cos(distance * TaskTimeWheelLayout.radiansPerRow)
        }
        let shade = 1 - 0.45 * near - 0.23 * middle - 0.16 * far
        opacity = Double(highContrast ? max(0.74, shade) : shade)
        blur = highContrast || reduceTransparency ? 0 : 0.6 * middle + 1.2 * far
        offset = TaskTimeWheelLayout.visualOffset(rows: rows, pitch: pitch)
    }
}

struct TaskTimeWheelColumn: View {
    let column: TaskTimeWheelSelection.Column
    let values: [Int]
    let selection: Int
    let displayedValue: Int
    let hasTime: Bool
    let size: CGFloat
    let onSelect: (Int) -> Void
    let onSettle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Namespace private var viewport
    @State private var position = ScrollPosition(y: 0)
    @State private var isSelecting = false

    private var layout: TaskTimeWheelLayout {
        TaskTimeWheelLayout(size: size, count: values.count)
    }

    var body: some View {
        let grid = layout
        let pitch = grid.pitch
        let height = grid.height
        let space = viewport
        let reduced = reduceMotion
        let reducedTransparency = reduceTransparency
        let increased = contrast == .increased
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                ForEach(values, id: \.self) { value in
                    Text(verbatim: String(format: "%02d", value == selection ? displayedValue : value))
                        .font(.system(size: size, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.colors.title)
                        .fixedSize()
                        .frame(width: size * 1.38, height: pitch)
                        .visualEffect { content, proxy in
                            let distance = proxy.frame(in: .named(space)).midY - height / 2
                            let depth = TaskTimeWheelDepth(
                                rows: distance / pitch, pitch: pitch, reduceMotion: reduced,
                                highContrast: increased, reduceTransparency: reducedTransparency
                            )
                            return content
                                .scaleEffect(x: depth.scale, y: depth.verticalScale)
                                .offset(y: depth.offset)
                                .opacity(depth.opacity)
                                .blur(radius: depth.blur)
                        }
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, grid.inset)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .named(space)) { location in
                guard !isSelecting, let center = values.firstIndex(of: selection),
                      let row = grid.tappedRow(at: location.y, centeredOn: center) else { return }
                choose(values[row])
            }
        }
        .frame(height: height)
        .coordinateSpace(name: viewport)
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(grid)
        .defaultScrollAnchor(initialAnchor, for: .initialOffset)
        .scrollPosition($position)
        .onChange(of: pitch, initial: true) { _, _ in
            isSelecting = false
            if let index = values.firstIndex(of: selection) {
                position.scrollTo(y: grid.offset(for: index))
            }
        }
        .onScrollGeometryChange(for: Int.self) { geometry in
            grid.row(at: geometry.contentOffset.y + geometry.contentInsets.top)
        } action: { _, row in
            guard isSelecting else { return }
            preview(row)
        }
        .onScrollPhaseChange { _, phase, context in
            if phase == .interacting {
                isSelecting = true
            } else if phase == .idle, isSelecting {
                isSelecting = false
                let offset = context.geometry.contentOffset.y + context.geometry.contentInsets.top
                let row = grid.row(at: offset)
                preview(row)
                // Interrupting deceleration can end a gesture without a new projected target.
                let center = grid.offset(for: row)
                if abs(offset - center) > 0.5 {
                    position.scrollTo(y: center)
                }
                onSettle()
            }
        }
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: 0.04),
                    .init(color: .black, location: 0.96), .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(column == .hour ? "小时" : "分钟")
        .accessibilityValue(hasTime ? String(displayedValue) : "未设置，候选 \(displayedValue)")
        .accessibilityHint("上下轻扫调整，轻点两下选用当前时间")
        .accessibilityAdjustableAction { direction in
            guard let index = values.firstIndex(of: selection) else { return }
            let next = index + (direction == .increment ? 1 : -1)
            if values.indices.contains(next) { choose(values[next]) }
        }
        .accessibilityAction { choose(selection) }
    }

    private var initialAnchor: UnitPoint {
        let index = values.firstIndex(of: selection) ?? 0
        return UnitPoint(x: 0.5, y: CGFloat(index) / CGFloat(max(1, values.count - 1)))
    }

    private func preview(_ row: Int) {
        guard values.indices.contains(row) else { return }
        let value = values[row]
        if value != selection { onSelect(value) }
    }

    private func choose(_ value: Int) {
        guard let index = values.firstIndex(of: value) else { return }
        isSelecting = false
        onSelect(value)
        onSettle()
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
            position.scrollTo(y: layout.offset(for: index))
        }
    }
}
