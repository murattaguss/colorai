import CoreGraphics

/// A plain RGBA8 (non-premultiplied on read-out) pixel buffer decoded from a `CGImage`.
/// All downstream CV stages (smoothing, color-space conversion, k-means) operate on this
/// value type rather than touching Core Graphics again, so the pipeline stays portable
/// and easy to unit test.
public struct RGBAPixelBuffer {
    public let width: Int
    public let height: Int
    public var pixels: [UInt8] // width * height * 4 bytes, RGBA order

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height * 4, "pixel buffer size must match width*height*4")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    /// Decodes `cgImage` into an RGBA8 buffer, downscaling (never upscaling) so the
    /// longer edge is at most `maxDimension`. Downscaling here keeps every downstream
    /// pass (which are O(pixels) or worse) fast enough to run in a background task on a
    /// mid-range device without ever leaving the device.
    public init?(cgImage: CGImage, maxDimension: Int) {
        guard cgImage.width > 0, cgImage.height > 0 else { return nil }

        let longerEdge = Double(max(cgImage.width, cgImage.height))
        let scale = min(1.0, Double(maxDimension) / longerEdge)
        let targetWidth = max(1, Int((Double(cgImage.width) * scale).rounded()))
        let targetHeight = max(1, Int((Double(cgImage.height) * scale).rounded()))
        let bytesPerRow = targetWidth * 4
        let byteCount = bytesPerRow * targetHeight

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let rawPointer = UnsafeMutableRawPointer.allocate(byteCount: byteCount, alignment: MemoryLayout<UInt8>.alignment)
        defer { rawPointer.deallocate() }
        rawPointer.initializeMemory(as: UInt8.self, repeating: 0, count: byteCount)

        guard let context = CGContext(
            data: rawPointer,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))

        let typedPointer = rawPointer.bindMemory(to: UInt8.self, capacity: byteCount)
        self.pixels = Array(UnsafeBufferPointer(start: typedPointer, count: byteCount))
        self.width = targetWidth
        self.height = targetHeight
    }

    @inline(__always)
    public func pixel(x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let offset = (y * width + x) * 4
        return (pixels[offset], pixels[offset + 1], pixels[offset + 2], pixels[offset + 3])
    }
}
