import UIKit

/// Exact flat sRGB fills used by the shader, the launch face and the result capsule.
enum MascotPalette {
    static func body(dark: Bool) -> UIColor {
        dark ? UIColor(red: 0.939, green: 0.939, blue: 0.942, alpha: 1)
             : UIColor(red: 0.048, green: 0.048, blue: 0.054, alpha: 1)
    }

    static func eyes(dark: Bool) -> UIColor {
        dark ? UIColor(white: 0.106, alpha: 1) : .white
    }
}
