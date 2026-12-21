import SwiftUI

// All artwork uses a 24-point square. Keep the line ends round even at small sizes.
private let iconStroke = StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)

private extension Path {
    mutating func line(_ points: (CGFloat, CGFloat)...) {
        addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
    }

    mutating func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
        addEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
    }

    mutating func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat) {
        addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h),
                       cornerSize: CGSize(width: radius, height: radius), style: .continuous)
    }

    mutating func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
    }
}

enum HomeActionIcon: CaseIterable, View {
    case settings, today, week, review, edit

    var body: some View {
        path.stroke(style: self == .settings
            ? StrokeStyle(lineWidth: 2, lineCap: .round)
            : iconStroke)
            .frame(width: 24, height: 24)
    }

    var path: Path {
        var p = Path()
        switch self {
        case .settings:
            p.line((3, 8), (21, 8))
            p.line((3, 16), (13, 16))
        case .today:
            p.addArc(center: CGPoint(x: 12, y: 12), radius: 9.08,
                     startAngle: .degrees(-10.6), endAngle: .degrees(298), clockwise: false)
            p.line((7.8, 11.35), (11.35, 14.95), (20.5, 5.4))
        case .week:
            // Reuse the tab's bound calendar without its animated 二.
            let calendar = HomeTabArtwork(surface: .routines, active: false, progress: 1)
            p.addPath(calendar.back)
            p.addPath(calendar.outline)
            p.line((6.83, 12.83), (9.12, 15.65), (14.24, 10.38))
        case .edit:
            // Open the corner of the page around a diagonally cut pen nib.
            p.move(to: CGPoint(x: 11.2, y: 3.9))
            p.addLine(to: CGPoint(x: 8.1, y: 3.9))
            p.curve(4.4, 3.9, 2.9, 5.4, 2.9, 9.1)
            p.addLine(to: CGPoint(x: 2.9, y: 15.8))
            p.curve(2.9, 19.5, 4.4, 21, 8.1, 21)
            p.addLine(to: CGPoint(x: 14.9, y: 21))
            p.curve(18.6, 21, 20.1, 19.5, 20.1, 15.8)
            p.addLine(to: CGPoint(x: 20.1, y: 12.8))
            p.line((8.1, 15.9), (9.15, 11.95), (17.65, 3.45))
            p.curve(19.6, 1.5, 22.5, 4.4, 20.55, 6.35)
            p.addLine(to: CGPoint(x: 12.05, y: 14.85))
            p.closeSubpath()
            p.line((15.8, 5.3), (18.7, 8.2))
        case .review:
            p.box(3.15, 2.85, 17.7, 18.3, radius: 4.6)
            p.line((7.9, 15.9), (7.9, 12.5))
            p.line((12, 15.9), (12, 8.05))
            p.line((16.1, 15.9), (16.1, 10.4))
            p = p.applying(CGAffineTransform(translationX: 12, y: 12)
                .rotated(by: -.pi / 45).translatedBy(x: -12, y: -12))
        }
        return p
    }
}

enum TaskSwipeIcon: CaseIterable {
    case nextWorkday, delete, setUrgent, clearUrgent

    var artwork: Path {
        var p = Path()
        switch self {
        case .nextWorkday:
            let calendar = HomeTabArtwork(surface: .routines, active: false, progress: 1)
            p.addPath(calendar.back)
            p.addPath(calendar.outline)
            p.line((6.9, 12.9), (14.1, 12.9))
            p.line((11.35, 9.9), (14.1, 12.9), (11.35, 15.9))
        case .delete:
            // A lifted lid above a gently tapered bin.
            p.line((3, 7), (20.7, 5.15))
            p.move(to: CGPoint(x: 8.1, y: 6.4))
            p.curve(7.85, 4, 8.55, 3.1, 10.45, 2.9)
            p.addLine(to: CGPoint(x: 12.35, y: 2.7))
            p.curve(14.25, 2.5, 15.1, 3.25, 15.35, 5.65)
            p.line((5, 9.8), (5.7, 17.6))
            p.curve(5.95, 20.1, 6.95, 21.1, 9.55, 21.1)
            p.addLine(to: CGPoint(x: 14.45, y: 21.1))
            p.curve(17.05, 21.1, 18.05, 20.1, 18.3, 17.6)
            p.addLine(to: CGPoint(x: 19.1, y: 8.35))
            p.line((9.7, 10.75), (10.05, 16.85))
            p.line((14.3, 10.75), (13.95, 16.85))
        case .setUrgent, .clearUrgent:
            p.line((4.5, 21.2), (4.5, 4.6))
            p.curve(10.3, 0.25, 14.1, 7.7, 20.1, 3.7)
            p.addLine(to: CGPoint(x: 20.1, y: 14.05))
            p.curve(14.1, 18.05, 10.3, 10.6, 4.5, 14.95)
            if self == .clearUrgent {
                var slash = Path()
                slash.line((2.6, 2.6), (21.4, 21.4))
                let gap = slash.strokedPath(StrokeStyle(lineWidth: 4.8, lineCap: .round))
                return p.strokedPath(iconStroke).subtracting(gap).union(slash.strokedPath(iconStroke))
            }
        }
        return p.strokedPath(iconStroke)
    }
}

// Rasterize each line icon once. Native swipe buttons take a single Image.
@MainActor
enum TaskSwipeImages {
    static let nextWorkday = template(.nextWorkday, fallback: "calendar")
    static let delete = template(.delete, fallback: "trash")
    static let setUrgent = template(.setUrgent, fallback: "flag")
    static let clearUrgent = template(.clearUrgent, fallback: "flag.slash")

    private static func template(_ icon: TaskSwipeIcon, fallback: String) -> Image {
        let renderer = ImageRenderer(content: icon.artwork.fill(.black).frame(width: 24, height: 24))
        renderer.scale = 3
        guard let bitmap = renderer.cgImage else { return Image(systemName: fallback) }
        return Image(decorative: bitmap, scale: renderer.scale).renderingMode(.template)
    }
}

enum ProfileIcon: CaseIterable, View {
    case completed, archive, archiveTime, bell, alarm, notification, digest
    case appearance, ambient, lock, cloud, storage, guide, test, export, about, refresh, trash

    var body: some View {
        path.stroke(style: iconStroke)
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }

    var path: Path {
        var p = Path()
        switch self {
        case .completed:
            p.circle(12, 12, 9.1)
            p.line((7.7, 12), (10.7, 15), (16.5, 9))
        case .archive:
            p.box(2, 3.8, 20, 5, radius: 1.9)
            p.line((3.7, 9), (4.3, 17.6))
            p.curve(4.4, 19.6, 5.5, 20.4, 7.6, 20.4)
            p.addLine(to: CGPoint(x: 16.4, y: 20.4))
            p.curve(18.5, 20.4, 19.6, 19.6, 19.7, 17.6)
            p.addLine(to: CGPoint(x: 20.3, y: 9))
            p.line((10, 12.5), (14, 12.5))
        case .archiveTime:
            p.move(to: CGPoint(x: 3, y: 9.3))
            p.curve(4.4, 5, 8, 2.8, 12.1, 2.8)
            p.curve(17.4, 2.8, 21.3, 6.8, 21.3, 12)
            p.curve(21.3, 17.2, 17.4, 21.2, 12.1, 21.2)
            p.curve(7.7, 21.2, 4, 18.5, 3, 14.4)
            p.line((2.6, 5.2), (2.6, 9.7), (7.1, 9.7))
            p.line((12, 7.6), (12, 12.4), (15.2, 14.5))
        case .bell:
            p.move(to: CGPoint(x: 12, y: 2.5))
            p.curve(7.8, 2.5, 5.7, 5.3, 5.7, 10)
            p.curve(5.7, 14.6, 2.7, 14.2, 2.7, 16.4)
            p.curve(2.7, 17.5, 3.5, 17.7, 5, 17.7)
            p.addLine(to: CGPoint(x: 19, y: 17.7))
            p.curve(20.5, 17.7, 21.3, 17.5, 21.3, 16.4)
            p.curve(21.3, 14.2, 18.3, 14.6, 18.3, 10)
            p.curve(18.3, 5.3, 16.2, 2.5, 12, 2.5)
            p.closeSubpath()
            p.move(to: CGPoint(x: 8.4, y: 18))
            p.curve(9, 22.7, 15, 22.7, 15.6, 18)
        case .alarm:
            p.circle(12, 13, 8.1)
            p.line((12, 8.8), (12, 13.4), (14.8, 15))
            p.line((2.3, 6), (5.7, 2.7))
            p.line((18.3, 2.7), (21.7, 6))
            p.line((6.4, 19), (4.7, 21))
            p.line((17.6, 19), (19.3, 21))
        case .notification:
            p.box(2.2, 5, 19.6, 14, radius: 4)
            p.circle(7, 12, 0.8)
            p.line((11, 10.3), (17.5, 10.3))
            p.line((11, 13.7), (15, 13.7))
        case .digest:
            p.line((2, 16.5), (22, 16.5))
            p.line((6, 20), (18, 20))
            p.move(to: CGPoint(x: 5.8, y: 16.3))
            p.curve(5.8, 8, 18.2, 8, 18.2, 16.3)
            p.line((12, 3), (12, 6))
            p.line((3.6, 6.6), (5.7, 8.7))
            p.line((20.4, 6.6), (18.3, 8.7))
        case .appearance:
            p.move(to: CGPoint(x: 12.5, y: 21))
            p.curve(6.7, 21, 2.4, 17.7, 2.4, 12.5)
            p.curve(2.4, 7, 6.9, 3, 12.6, 3)
            p.curve(17.9, 3, 21.7, 6, 21.7, 10)
            p.curve(21.7, 14.8, 15.8, 12, 16.8, 16.1)
            p.curve(17.6, 19.4, 16.4, 21, 12.5, 21)
            p.circle(7.1, 12.6, 0.8)
            p.circle(10.5, 8.3, 0.8)
            p.circle(15.7, 8.1, 0.8)
        case .ambient:
            p.move(to: CGPoint(x: 9.6, y: 5))
            p.curve(10.9, 10.6, 11.6, 11.4, 17, 13)
            p.curve(11.6, 14.6, 10.9, 15.4, 9.6, 21)
            p.curve(8.3, 15.4, 7.6, 14.6, 2.2, 13)
            p.curve(7.6, 11.4, 8.3, 10.6, 9.6, 5)
            p.closeSubpath()
            p.line((18.5, 2.3), (18.5, 8))
            p.line((15.7, 5.2), (21.3, 5.2))
            p.circle(19.5, 18.5, 0.8)
        case .lock:
            p.line((12, 2), (19.1, 4.4))
            p.curve(20.2, 4.8, 20.4, 5.1, 20.4, 6.7)
            p.curve(20.4, 14.5, 20.2, 17, 12, 22)
            p.curve(3.8, 17, 3.6, 14.5, 3.6, 6.7)
            p.curve(3.6, 5.1, 3.8, 4.8, 4.9, 4.4)
            p.closeSubpath()
            p.box(9, 10.6, 6, 5, radius: 1.4)
            p.move(to: CGPoint(x: 10.3, y: 10.4))
            p.curve(10, 6.4, 14, 6.4, 13.7, 10.4)
        case .cloud:
            p.move(to: CGPoint(x: 6.8, y: 19))
            p.curve(0.6, 19, 0.3, 10.3, 6, 9.4)
            p.curve(7.4, 2, 18, 2.7, 18.5, 10.1)
            p.curve(23.9, 10.8, 23.2, 19, 17.3, 19)
            p.closeSubpath()
        case .storage:
            p.box(2.4, 12, 19.2, 8, radius: 3)
            p.move(to: CGPoint(x: 2.6, y: 14.1))
            p.addLine(to: CGPoint(x: 5.1, y: 6.2))
            p.curve(5.6, 4.6, 6.5, 4, 8.3, 4)
            p.addLine(to: CGPoint(x: 15.7, y: 4))
            p.curve(17.5, 4, 18.4, 4.6, 18.9, 6.2)
            p.addLine(to: CGPoint(x: 21.4, y: 14.1))
            p.line((6.1, 16), (8.1, 16))
        case .test:
            p.circle(12, 12, 9.6)
            p.line((5.7, 12.4), (8.6, 12.4), (10.5, 7.4), (13.5, 16.6), (15.4, 12.4), (18.3, 12.4))
        case .export:
            p.move(to: CGPoint(x: 7, y: 8.5))
            p.addLine(to: CGPoint(x: 5.5, y: 8.5))
            p.curve(4, 8.5, 3, 9.6, 3, 11)
            p.line((3, 11), (3, 18.5))
            p.curve(3, 20, 4, 21, 5.5, 21)
            p.addLine(to: CGPoint(x: 18.5, y: 21))
            p.curve(20, 21, 21, 20, 21, 18.5)
            p.addLine(to: CGPoint(x: 21, y: 11))
            p.curve(21, 9.6, 20, 8.5, 18.5, 8.5)
            p.addLine(to: CGPoint(x: 17, y: 8.5))
            p.line((12, 15), (12, 2.6))
            p.line((8.4, 6.1), (12, 2.5), (15.6, 6.1))
        case .guide:
            p.move(to: CGPoint(x: 12, y: 6))
            p.curve(9, 4, 5, 4, 2, 5)
            p.addLine(to: CGPoint(x: 2, y: 19))
            p.curve(5, 18, 9, 18, 12, 20)
            p.curve(15, 18, 19, 18, 22, 19)
            p.addLine(to: CGPoint(x: 22, y: 5))
            p.curve(19, 4, 15, 4, 12, 6)
            p.addLine(to: CGPoint(x: 12, y: 20))
        case .about:
            p.circle(12, 12, 9.3)
            p.circle(12, 7.7, 0.8)
            p.line((12, 11.1), (12, 16.7))
        case .refresh:
            p.addArc(center: CGPoint(x: 12, y: 12), radius: 8.7,
                     startAngle: .degrees(7), endAngle: .degrees(333), clockwise: false)
            p.line((19.9, 3), (19.9, 8.1), (14.8, 8.1))
        case .trash:
            p.line((3, 6.4), (21, 6.4))
            p.line((9, 6), (9, 3.1), (15, 3.1), (15, 6))
            p.line((5, 6.5), (5.9, 18.3))
            p.curve(6, 20.5, 7, 21, 9, 21)
            p.addLine(to: CGPoint(x: 15, y: 21))
            p.curve(17, 21, 18, 20.5, 18.1, 18.3)
            p.addLine(to: CGPoint(x: 19, y: 6.5))
            p.line((10, 10.5), (10, 16.6))
            p.line((14, 10.5), (14, 16.6))
        }
        return p
    }
}

// The foreground details cut through the selected silhouette to the actual
// capsule underneath. No background-color assumptions in dark mode or in motion.
struct HomeTabArtwork {
    var eyeOpenness: CGFloat = 1
    var back = Path()
    var outline = Path()
    var detail = Path()
    var page: TurningPage?

    init(surface: RootSurface, active: Bool, progress: CGFloat) {
        let t = active ? min(1, max(0, progress)) : 1
        switch surface {
        case .today:
            let blink = sin(.pi * min(1, t * 1.42))
            eyeOpenness = 1 - 0.86 * blink * blink * blink
        case .routines:
            back.move(to: CGPoint(x: 17.4, y: 4.6))
            back.addQuadCurve(to: CGPoint(x: 18.95, y: 6.2), control: CGPoint(x: 18.65, y: 4.7))
            back.addLine(to: CGPoint(x: 22, y: 17.6))
            back.addQuadCurve(to: CGPoint(x: 20.6, y: 19.4), control: CGPoint(x: 22.4, y: 19.4))
            back.addLine(to: CGPoint(x: 16.55, y: 19.4))
            back.line((9.3, 2.35), (8.62, 6))
            back.line((15.1, 2.35), (14.42, 6))

            outline.move(to: CGPoint(x: 4.85, y: 7))
            outline.addQuadCurve(to: CGPoint(x: 7.7, y: 4.6), control: CGPoint(x: 5.2, y: 4.6))
            outline.addLine(to: CGPoint(x: 16.1, y: 4.6))
            outline.addQuadCurve(to: CGPoint(x: 18.5, y: 7.45), control: CGPoint(x: 19, y: 4.6))
            outline.addLine(to: CGPoint(x: 16.45, y: 18.75))
            outline.addQuadCurve(to: CGPoint(x: 13.85, y: 21), control: CGPoint(x: 16.1, y: 21))
            outline.addLine(to: CGPoint(x: 4.3, y: 21))
            outline.addQuadCurve(to: CGPoint(x: 2.25, y: 18.35), control: CGPoint(x: 1.75, y: 21))
            outline.closeSubpath()

            // The old sheet folds up to the binding as the two strokes of 二 appear.
            let fold = Self.ease(t * 1.62)
            if fold < 1 { page = TurningPage(fold: fold) }
            let short = Self.ease((t - 0.36) / 0.42)
            let long = Self.ease((t - 0.56) / 0.44)
            if short > 0 { detail.line((8.95, 11.2), (8.95 + 3.7 * short, 11.2)) }
            if long > 0 { detail.line((7.15, 15.2), (7.15 + 6.05 * long, 15.2)) }
        case .screenshots:
            let lift = sin(.pi * t) * (1 - t) * 2
            back.move(to: CGPoint(x: 6.5, y: 4.5))
            back.curve(7.1, 2.5, 8.3, 2.2, 10.2, 2.5)
            back.addLine(to: CGPoint(x: 18.2, y: 3.7))
            back.curve(21.3, 4.1, 22, 5.3, 21.6, 8.2)
            back.addLine(to: CGPoint(x: 20.6, y: 15.4))
            back.curve(20.5, 16.1, 20.3, 16.6, 19.9, 17)
            back = back.offsetBy(dx: 0.8 * lift, dy: -1.1 * lift)
            outline.box(2.5, 6.6, 14.7, 14.5, radius: 3.6)
            detail.circle(12.6, 11, 0.8)
            detail.line((5.7, 16.7), (8.6, 13.6), (12.2, 17.1))
            let tilt = CGAffineTransform(translationX: 10, y: 14)
                .rotated(by: -0.065 - 0.13 * lift).translatedBy(x: -10, y: -14)
            outline = outline.applying(tilt)
            detail = detail.applying(tilt)
        }
    }

    private static func ease(_ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    struct TurningPage {
        let heightFraction: CGFloat
        let shade: CGFloat
        var sheet = Path()
        var edge = Path()
        var marks = Path()

        init(fold: CGFloat) {
            let h = 1 - fold
            heightFraction = h
            shade = sin(.pi * fold)
            let left = CGPoint(x: 5.15 - 0.4 * h, y: 7 + 13.25 * h)
            let right = CGPoint(x: 17.93 - 4.3 * h, y: left.y)
            sheet.line((5.15, 7), (17.93, 7), (17.93 - 2.2 * h, 7 + 10.7 * h))
            sheet.addQuadCurve(to: right, control: CGPoint(x: 17.93 - 2.6 * h, y: left.y))
            sheet.addLine(to: left)
            sheet.addQuadCurve(to: CGPoint(x: 5.15 - 2.13 * h, y: 7 + 10.7 * h),
                               control: CGPoint(x: 5.15 - 2.8 * h, y: left.y))
            sheet.closeSubpath()
            edge.addLines([left, right])
            if h > 0.12 {
                marks.line((8.95 + fold * 0.7, 7 + h * 4.2), (12.65 + fold * 0.7, 7 + h * 4.2))
                marks.line((7.15 + fold * 1.3, 7 + h * 8.2), (13.2 + fold * 1.3, 7 + h * 8.2))
            }
        }
    }
}

struct HomeTabIcon: View {
    let surface: RootSurface
    let active: Bool
    let activation: UInt
    var ballDiameter: CGFloat = 21.8
    var eyesClosed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        KeyframeAnimator(initialValue: CGFloat(1), trigger: activation) { progress in
            let art = HomeTabArtwork(surface: surface, active: active, progress: reduceMotion ? 1 : progress)
            ZStack {
                if surface == .today {
                    TaskFollowMascotView(colorScheme: colorScheme, eyeOpenness: eyesClosed ? 0.14 : art.eyeOpenness)
                        .frame(width: ballDiameter, height: ballDiameter)
                        .compositingGroup()
                        .opacity(active ? 1 : 0.54)
                } else {
                    art.back.stroke(style: iconStroke)
                    art.outline.stroke(style: iconStroke)
                    if active { art.outline.fill() }
                    art.detail.stroke(style: iconStroke)
                        .blendMode(active ? .destinationOut : .normal)
                    if let page = art.page {
                        page.sheet.fill(.gray.opacity(0.52 * page.shade))
                        page.edge.stroke(lineWidth: 1.05)
                            .opacity(0.65 * page.shade)
                            .blendMode(.destinationOut)
                        page.marks.stroke(style: StrokeStyle(lineWidth: 1.6 * page.heightFraction, lineCap: .round))
                            .blendMode(.destinationOut)
                    }
                }
            }
            .frame(width: 24, height: 24)
            .compositingGroup()
        } keyframes: { _ in
            MoveKeyframe(0)
            LinearKeyframe(1, duration: 0.38)
        }
    }
}
