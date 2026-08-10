import Foundation

/// A hand-rolled edge-preserving bilateral filter. It smooths flat color regions (so
/// k-means produces clean, blob-like clusters) while keeping strong edges sharp (so the
/// final puzzle outline lands where a human would actually draw it), mirroring the role
/// `cv2.bilateralFilter` plays in the reference OpenCV pipeline.
enum BilateralSmoother {
    static func smooth(_ buffer: RGBAPixelBuffer, radius: Int, iterations: Int) -> RGBAPixelBuffer {
        guard radius > 0, iterations > 0 else { return buffer }

        var current = buffer
        let sigmaSpace = Double(radius)
        let sigmaColor = 24.0

        for _ in 0..<iterations {
            current = applyPass(current, radius: radius, sigmaSpace: sigmaSpace, sigmaColor: sigmaColor)
        }
        return current
    }

    private static func applyPass(_ buffer: RGBAPixelBuffer, radius: Int, sigmaSpace: Double, sigmaColor: Double) -> RGBAPixelBuffer {
        let width = buffer.width
        let height = buffer.height
        var output = buffer.pixels

        let twoSigmaSpaceSq = 2 * sigmaSpace * sigmaSpace
        let twoSigmaColorSq = 2 * sigmaColor * sigmaColor

        buffer.pixels.withUnsafeBufferPointer { src in
            output.withUnsafeMutableBufferPointer { dst in
                for y in 0..<height {
                    for x in 0..<width {
                        let centerOffset = (y * width + x) * 4
                        let cr = Double(src[centerOffset])
                        let cg = Double(src[centerOffset + 1])
                        let cb = Double(src[centerOffset + 2])

                        var sumR = 0.0, sumG = 0.0, sumB = 0.0, sumWeight = 0.0

                        let yStart = max(0, y - radius), yEnd = min(height - 1, y + radius)
                        let xStart = max(0, x - radius), xEnd = min(width - 1, x + radius)

                        for ny in yStart...yEnd {
                            for nx in xStart...xEnd {
                                let offset = (ny * width + nx) * 4
                                let nr = Double(src[offset])
                                let ng = Double(src[offset + 1])
                                let nb = Double(src[offset + 2])

                                let dx = Double(nx - x)
                                let dy = Double(ny - y)
                                let spatialDistSq = dx * dx + dy * dy
                                let colorDistSq = (nr - cr) * (nr - cr) + (ng - cg) * (ng - cg) + (nb - cb) * (nb - cb)

                                let weight = exp(-spatialDistSq / twoSigmaSpaceSq - colorDistSq / twoSigmaColorSq)
                                sumR += nr * weight
                                sumG += ng * weight
                                sumB += nb * weight
                                sumWeight += weight
                            }
                        }

                        guard sumWeight > 0 else { continue }
                        dst[centerOffset] = UInt8(clamping: Int((sumR / sumWeight).rounded()))
                        dst[centerOffset + 1] = UInt8(clamping: Int((sumG / sumWeight).rounded()))
                        dst[centerOffset + 2] = UInt8(clamping: Int((sumB / sumWeight).rounded()))
                        dst[centerOffset + 3] = src[centerOffset + 3]
                    }
                }
            }
        }

        return RGBAPixelBuffer(width: width, height: height, pixels: output)
    }
}
