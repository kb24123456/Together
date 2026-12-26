import UIKit

/// The surface grows; its single, reparented mascot and text never stretch.
@MainActor
final class TaskUpdateNotice: UIView {
    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityIdentifier = "together.task-update-notice"
        layer.masksToBounds = true
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.isAccessibilityElement = false
        addSubview(label)
    }

    required init?(coder: NSCoder) { nil }

    func configure(message: String, announcement: String, diameter: CGFloat, isDark: Bool) -> CGFloat {
        label.text = message
        accessibilityLabel = announcement
        // The toolbar height limits text growth; preserve the full result for VoiceOver.
        label.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(
            for: .systemFont(ofSize: 15, weight: .medium),
            maximumPointSize: min(24, diameter * 0.6), compatibleWith: traitCollection
        )
        label.textColor = MascotPalette.eyes(dark: isDark)
        backgroundColor = MascotPalette.body(dark: isDark)
        layer.cornerRadius = diameter / 2
        return ceil(label.intrinsicContentSize.width) + diameter + 28
    }

    func placeText(diameter: CGFloat, width: CGFloat) {
        label.frame = CGRect(x: diameter + 8, y: 0,
                             width: max(0, width - diameter - 28), height: diameter)
    }
}
