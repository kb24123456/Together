import ActivityKit
import SwiftUI
import WidgetKit

struct TaskCreationFeedbackLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TaskCreationFeedbackActivityAttributes.self) { context in
            TaskCreationConfirmationMark(confirmed: context.state.showsCheckmark)
                .frame(maxWidth: .infinity)
                .padding()
        } dynamicIsland: { context in
            let confirmed = context.state.showsCheckmark
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    TaskCreationConfirmationMark(confirmed: confirmed)
                }
            } compactLeading: {
                TaskCreationConfirmationMark(confirmed: confirmed)
            } compactTrailing: {
                EmptyView()
            } minimal: {
                TaskCreationConfirmationMark(confirmed: confirmed)
            }
        }
    }
}

private struct TaskCreationConfirmationMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var luminanceReduced

    let confirmed: Bool

    private var animate: Bool { !reduceMotion && !luminanceReduced }
    private let circleDuration = 0.32
    private let stroke = StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)

    var body: some View {
        Image(systemName: "circle")
            .font(.footnote.weight(.semibold))
            .hidden()
            .overlay {
                ZStack {
                    Circle()
                        .strokeBorder(.primary.opacity(0.24), lineWidth: stroke.lineWidth)

                    Circle()
                        .inset(by: stroke.lineWidth / 2)
                        .trim(from: 0, to: confirmed ? 1 : 0)
                        .rotation(.degrees(-90))
                        .stroke(.primary, style: stroke)
                        .animation(animate ? .easeOut(duration: circleDuration) : nil, value: confirmed)

                    ConfirmationCheckmark()
                        .trim(from: 0, to: confirmed ? 1 : 0)
                        .stroke(.primary, style: stroke)
                        .animation(
                            animate ? .easeOut(duration: 0.19).delay(circleDuration) : nil,
                            value: confirmed
                        )
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(confirmed ? Text("待办已添加") : Text("正在创建待办"))
    }
}

private struct ConfirmationCheckmark: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.width * 0.28, y: rect.height * 0.51))
            path.addLine(to: CGPoint(x: rect.width * 0.44, y: rect.height * 0.67))
            path.addLine(to: CGPoint(x: rect.width * 0.73, y: rect.height * 0.35))
        }
    }
}
