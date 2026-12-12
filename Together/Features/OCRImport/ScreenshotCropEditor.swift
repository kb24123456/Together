import SwiftUI

struct ScreenshotCropEditor: View {
    let image: CGImage
    @Binding var selection: CGRect
    @Binding var isDragging: Bool
    @GestureState private var preview: CGRect?

    var body: some View {
        GeometryReader { proxy in
            let frame = imageFrame(in: proxy.size)
            let crop = preview ?? selection
            let rect = frameForCrop(crop, in: frame)
            let radius = min(28, frame.width * 0.11, frame.height * 0.11)
            let cropRadius = crop == ScreenshotCrop.full ? radius : min(5, rect.width / 5, rect.height / 5)
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .frame(width: frame.width, height: frame.height)
                    .overlay {
                        if crop != ScreenshotCrop.full {
                            Path { path in
                                path.addRect(CGRect(origin: .zero, size: frame.size))
                                path.addRect(rect.offsetBy(dx: -frame.minX, dy: -frame.minY))
                            }
                            .fill(.black.opacity(0.64), style: FillStyle(eoFill: true))
                        }
                    }
                    .clipShape(.rect(cornerRadius: radius))
                    .position(x: frame.midX, y: frame.midY)

                RoundedRectangle(cornerRadius: cropRadius + 3, style: .continuous)
                    .stroke(.white.opacity(0.3), lineWidth: 1)
                    .frame(width: rect.width + 6, height: rect.height + 6)
                    .position(x: rect.midX, y: rect.midY)

                ForEach(ScreenshotCrop.allCases, id: \.self) { target in
                    handle(target, rect: rect, radius: cropRadius)
                        .position(target.point(in: rect))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(drag(in: frame))
        }
        .onChange(of: preview != nil) { _, active in isDragging = active }
    }

    private func imageFrame(in size: CGSize) -> CGRect {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let scale = min(max(1, size.width - 48) / width, max(1, size.height - 48) / height)
        return CGRect(x: (size.width - width * scale) / 2, y: (size.height - height * scale) / 2,
                      width: width * scale, height: height * scale)
    }

    private func frameForCrop(_ crop: CGRect, in frame: CGRect) -> CGRect {
        CGRect(x: frame.minX + crop.minX * frame.width, y: frame.minY + crop.minY * frame.height,
               width: crop.width * frame.width, height: crop.height * frame.height)
    }

    private func drag(in frame: CGRect) -> some Gesture {
        let initial = selection
        let rect = frameForCrop(initial, in: frame)
        func result(_ value: DragGesture.Value) -> CGRect? {
            let target = ScreenshotCrop.target(at: value.startLocation, in: rect)
            let delta = CGSize(width: value.translation.width / frame.width, height: value.translation.height / frame.height)
            return target?.applying(delta, to: initial)
        }
        return DragGesture(minimumDistance: 2)
            .updating($preview) { value, state, _ in state = result(value) }
            .onEnded { value in
                if let result = result(value) { selection = result }
            }
    }

    private func handle(_ target: ScreenshotCrop, rect: CGRect, radius: CGFloat) -> some View {
        let anchor = target.anchor
        let breadth = min(rect.width, rect.height)
        let length = min(36, breadth * 0.3)
        return ZStack {
            Color.clear
            if target != .move {
                if anchor.x == 0.5 || anchor.y == 0.5 {
                    Capsule()
                        .frame(width: anchor.x == 0.5 ? min(32, rect.width * 0.28) : 2.5,
                               height: anchor.y == 0.5 ? min(32, rect.height * 0.28) : 2.5)
                        .offset(x: (anchor.x - 0.5) * 6, y: (anchor.y - 0.5) * 6)
                } else {
                    Path { path in
                        path.move(to: CGPoint(x: 19, y: 19 + length))
                        path.addArc(tangent1End: CGPoint(x: 19, y: 19),
                                    tangent2End: CGPoint(x: 19 + length, y: 19), radius: min(radius + 3, length))
                        path.addLine(to: CGPoint(x: 19 + length, y: 19))
                    }
                    .stroke(style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .scaleEffect(x: anchor.x == 0 ? 1 : -1, y: anchor.y == 0 ? 1 : -1)
                }
            }
        }
        .frame(width: 44, height: 44)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.65), radius: 1.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(target.label)
        .accessibilityValue("横向 \(Int(target.point(in: selection).x * 100))%，纵向 \(Int(target.point(in: selection).y * 100))%")
        .accessibilityActions {
            if anchor.x != 0.5 || target == .move {
                Button("向左移") { selection = target.applying(CGSize(width: -0.05, height: 0), to: selection) }
                Button("向右移") { selection = target.applying(CGSize(width: 0.05, height: 0), to: selection) }
            }
            if anchor.y != 0.5 || target == .move {
                Button("向上移") { selection = target.applying(CGSize(width: 0, height: -0.05), to: selection) }
                Button("向下移") { selection = target.applying(CGSize(width: 0, height: 0.05), to: selection) }
            }
        }
    }
}

private extension ScreenshotCrop {
    var label: String {
        switch self {
        case .topLeft: "选框左上角"
        case .top: "选框上边"
        case .topRight: "选框右上角"
        case .right: "选框右边"
        case .bottomRight: "选框右下角"
        case .bottom: "选框下边"
        case .bottomLeft: "选框左下角"
        case .left: "选框左边"
        case .move: "移动选框"
        }
    }
}
