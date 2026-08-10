import Foundation

/// A color in the CIE L*a*b* color space, chosen for k-means clustering because Euclidean
/// distance in LAB tracks human-perceived color difference far better than raw RGB
/// distance, which is what keeps the quantized regions visually coherent.
struct LabColor: Sendable, Equatable {
    var l: Double
    var a: Double
    var b: Double
}

enum ColorSpaceConversion {
    static func labPixels(from buffer: RGBAPixelBuffer) -> [LabColor] {
        var result = [LabColor]()
        result.reserveCapacity(buffer.width * buffer.height)
        buffer.pixels.withUnsafeBufferPointer { src in
            var i = 0
            while i < src.count {
                result.append(labColor(r: src[i], g: src[i + 1], b: src[i + 2]))
                i += 4
            }
        }
        return result
    }

    static func labColor(r: UInt8, g: UInt8, b: UInt8) -> LabColor {
        let (x, y, z) = xyz(r: r, g: g, b: b)
        return lab(x: x, y: y, z: z)
    }

    static func rgb(from lab: LabColor) -> (r: UInt8, g: UInt8, b: UInt8) {
        let fy = (lab.l + 16) / 116
        let fx = fy + lab.a / 500
        let fz = fy - lab.b / 200

        let x = referenceWhiteX * labFInverse(fx)
        let y = referenceWhiteY * labFInverse(fy)
        let z = referenceWhiteZ * labFInverse(fz)

        let rl = 3.2404542 * x - 1.5371385 * y - 0.4985314 * z
        let gl = -0.9692660 * x + 1.8760108 * y + 0.0415560 * z
        let bl = 0.0556434 * x - 0.2040259 * y + 1.0572252 * z

        return (gammaEncode(rl), gammaEncode(gl), gammaEncode(bl))
    }

    static func hexString(from lab: LabColor) -> String {
        let (r, g, b) = rgb(from: lab)
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    // MARK: - sRGB <-> linear <-> XYZ <-> LAB (D65 reference white)

    private static let referenceWhiteX = 0.95047
    private static let referenceWhiteY = 1.0
    private static let referenceWhiteZ = 1.08883
    private static let delta = 6.0 / 29.0

    private static func srgbToLinear(_ channel: UInt8) -> Double {
        let c = Double(channel) / 255.0
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func xyz(r: UInt8, g: UInt8, b: UInt8) -> (Double, Double, Double) {
        let rl = srgbToLinear(r)
        let gl = srgbToLinear(g)
        let bl = srgbToLinear(b)
        let x = 0.4124564 * rl + 0.3575761 * gl + 0.1804375 * bl
        let y = 0.2126729 * rl + 0.7151522 * gl + 0.0721750 * bl
        let z = 0.0193339 * rl + 0.1191920 * gl + 0.9503041 * bl
        return (x, y, z)
    }

    private static func labF(_ t: Double) -> Double {
        t > delta * delta * delta ? cbrt(t) : (t / (3 * delta * delta) + 4.0 / 29.0)
    }

    private static func lab(x: Double, y: Double, z: Double) -> LabColor {
        let fx = labF(x / referenceWhiteX)
        let fy = labF(y / referenceWhiteY)
        let fz = labF(z / referenceWhiteZ)
        return LabColor(l: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz))
    }

    private static func labFInverse(_ t: Double) -> Double {
        t > delta ? t * t * t : 3 * delta * delta * (t - 4.0 / 29.0)
    }

    private static func gammaEncode(_ linear: Double) -> UInt8 {
        let clampedLinear = min(max(linear, 0), 1)
        let encoded = clampedLinear <= 0.0031308
            ? clampedLinear * 12.92
            : 1.055 * pow(clampedLinear, 1.0 / 2.4) - 0.055
        return UInt8(clamping: Int((encoded * 255).rounded()))
    }
}
