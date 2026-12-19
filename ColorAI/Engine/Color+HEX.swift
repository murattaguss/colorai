import SwiftUI

extension Color {
    /// Parses #RGB, #RRGGBB or #RRGGBBAA (the # is optional). Returns nil for invalid input.
    init?(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        switch hexSanitized.count {
        case 3:
            hexSanitized = hexSanitized.map { "\($0)\($0)" }.joined()
        case 6, 8:
            break
        default:
            return nil
        }

        var rgb: UInt64 = 0
        guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else { return nil }

        let r: Double
        let g: Double
        let b: Double
        let a: Double

        if hexSanitized.count == 8 {
            r = Double((rgb & 0xFF00_0000) >> 24) / 255.0
            g = Double((rgb & 0x00FF_0000) >> 16) / 255.0
            b = Double((rgb & 0x0000_FF00) >> 8) / 255.0
            a = Double(rgb & 0x0000_00FF) / 255.0
        } else {
            r = Double((rgb & 0xFF0000) >> 16) / 255.0
            g = Double((rgb & 0x00FF00) >> 8) / 255.0
            b = Double(rgb & 0x0000FF) / 255.0
            a = 1.0
        }

        self.init(red: r, green: g, blue: b, opacity: a)
    }

    /// True if the color is light (relative luminance). Used to pick black or white text on
    /// swatches.
    var isLight: Bool {
        #if canImport(UIKit)
        let uiColor = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        return luminance > 0.6
        #else
        return true
        #endif
    }

    /// #RRGGBB string for the color, used when saving the palette.
    var hexString: String {
        #if canImport(UIKit)
        let uiColor = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let ri = Int((r * 255).rounded())
        let gi = Int((g * 255).rounded())
        let bi = Int((b * 255).rounded())
        return String(format: "#%02X%02X%02X", ri, gi, bi)
        #else
        return "#000000"
        #endif
    }
}
