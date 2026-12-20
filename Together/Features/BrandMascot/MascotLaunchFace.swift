import SwiftUI
import UIKit

/// A temporary pose inside the one moving artwork. Its eyes share the tab icon's
/// exact projection, even while Rive is loading or the home list becomes overdue.
final class MascotLaunchFace: UIView {
    private let eyes = CAShapeLayer()
    override class var layerClass: AnyClass { CAGradientLayer.self }

    init(frame: CGRect, isDark: Bool) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        layer.cornerRadius = bounds.width / 2
        layer.masksToBounds = true
        let gradient = layer as! CAGradientLayer
        gradient.startPoint = .zero
        gradient.endPoint = CGPoint(x: 1, y: 1)
        eyes.frame = bounds
        eyes.path = TaskFollowMascotEyes().path(in: bounds).cgPath
        layer.addSublayer(eyes)
        configure(isDark: isDark)
    }

    required init?(coder: NSCoder) { nil }

    func configure(isDark: Bool) {
        func gray(_ value: CGFloat) -> CGColor { UIColor(white: value / 255, alpha: 1).cgColor }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        (layer as! CAGradientLayer).colors = isDark ? [gray(240), gray(213)] : [gray(16), gray(3)]
        eyes.fillColor = isDark ? gray(27) : gray(255)
        CATransaction.commit()
    }

    func returnGaze(duration: TimeInterval) {
        let animation = CABasicAnimation(keyPath: "path")
        animation.fromValue = eyes.path
        let target = MascotLaunchGaze.forwardEyes()
        animation.toValue = target
        animation.beginTime = eyes.convertTime(CACurrentMediaTime(), from: nil) + duration * 0.50
        animation.duration = duration * 0.46
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        animation.fillMode = .backwards
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        eyes.path = target
        eyes.add(animation, forKey: "returnGaze")
        CATransaction.commit()
    }
}
