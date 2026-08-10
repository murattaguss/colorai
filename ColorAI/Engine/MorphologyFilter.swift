/// Binary morphological opening (erode then dilate), applied independently to each
/// color's mask within the shared per-pixel label grid using a 3x3 structuring element.
/// This mirrors `cv2.MORPH_OPEN` in the reference pipeline: it deletes single-pixel and
/// thin noise specks that k-means quantization otherwise leaves behind, before those
/// specks turn into unplayably tiny regions during contour extraction.
enum MorphologyFilter {
    static func open(colorIndices: [Int], width: Int, height: Int, colorCount: Int) -> [Int] {
        let original = colorIndices
        var working = colorIndices

        for color in 0..<colorCount {
            let eroded = erode(colorIndices: original, width: width, height: height, color: color)
            working = dilate(mask: eroded, colorIndices: working, width: width, height: height, color: color)
        }

        return working
    }

    private static func erode(colorIndices: [Int], width: Int, height: Int, color: Int) -> [Bool] {
        var result = [Bool](repeating: false, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let index = y * width + x
                guard colorIndices[index] == color else { continue }

                var allMatch = true
                for dy in -1...1 where allMatch {
                    for dx in -1...1 where allMatch {
                        let nx = x + dx, ny = y + dy
                        if nx < 0 || nx >= width || ny < 0 || ny >= height {
                            allMatch = false
                        } else if colorIndices[ny * width + nx] != color {
                            allMatch = false
                        }
                    }
                }
                result[index] = allMatch
            }
        }
        return result
    }

    private static func dilate(mask: [Bool], colorIndices: [Int], width: Int, height: Int, color: Int) -> [Int] {
        var result = colorIndices
        var next = [Bool](repeating: false, count: width * height)

        for y in 0..<height {
            for x in 0..<width {
                guard mask[y * width + x] else { continue }
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                        next[ny * width + nx] = true
                    }
                }
            }
        }

        for i in 0..<result.count where next[i] {
            result[i] = color
        }
        return result
    }
}
