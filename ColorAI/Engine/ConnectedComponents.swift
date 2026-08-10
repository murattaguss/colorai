/// The result of labeling a per-pixel color-index grid into 4-connected same-color
/// components. Bounding boxes are computed inline during the flood fill (not in a
/// separate pass) so later stages can crop straight to each component's footprint
/// instead of rescanning the whole image.
struct ConnectedComponents {
    let width: Int
    let height: Int
    let componentIds: [Int]
    let componentColorIndex: [Int]
    let componentPixelCount: [Int]
    let boundingBoxes: [(minX: Int, minY: Int, maxX: Int, maxY: Int)]
}

enum ComponentLabeler {
    /// Iterative (stack-based, not recursive) flood fill so a single large connected
    /// region — a sky, a wall — can't blow the call stack.
    static func label(colorIndices: [Int], width: Int, height: Int) -> ConnectedComponents {
        var componentIds = [Int](repeating: -1, count: width * height)
        var componentColorIndex: [Int] = []
        var componentPixelCount: [Int] = []
        var boundingBoxes: [(minX: Int, minY: Int, maxX: Int, maxY: Int)] = []
        var stack: [Int] = []
        stack.reserveCapacity(1024)

        for startIndex in 0..<colorIndices.count {
            guard componentIds[startIndex] == -1 else { continue }
            let color = colorIndices[startIndex]
            let newId = componentColorIndex.count
            componentIds[startIndex] = newId
            stack.removeAll(keepingCapacity: true)
            stack.append(startIndex)

            var pixelCount = 0
            var minX = startIndex % width, maxX = startIndex % width
            var minY = startIndex / width, maxY = startIndex / width

            while let index = stack.popLast() {
                pixelCount += 1
                let x = index % width
                let y = index / width
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }

                if x > 0 {
                    let n = index - 1
                    if componentIds[n] == -1 && colorIndices[n] == color { componentIds[n] = newId; stack.append(n) }
                }
                if x < width - 1 {
                    let n = index + 1
                    if componentIds[n] == -1 && colorIndices[n] == color { componentIds[n] = newId; stack.append(n) }
                }
                if y > 0 {
                    let n = index - width
                    if componentIds[n] == -1 && colorIndices[n] == color { componentIds[n] = newId; stack.append(n) }
                }
                if y < height - 1 {
                    let n = index + width
                    if componentIds[n] == -1 && colorIndices[n] == color { componentIds[n] = newId; stack.append(n) }
                }
            }

            componentColorIndex.append(color)
            componentPixelCount.append(pixelCount)
            boundingBoxes.append((minX, minY, maxX, maxY))
        }

        return ConnectedComponents(
            width: width,
            height: height,
            componentIds: componentIds,
            componentColorIndex: componentColorIndex,
            componentPixelCount: componentPixelCount,
            boundingBoxes: boundingBoxes
        )
    }
}

/// A cropped boolean footprint for a single component, addressed in the component's own
/// local coordinate space. `originX`/`originY` translate back into full-canvas pixel
/// coordinates. Cropping to the bounding box (rather than testing against the full
/// image) keeps contour tracing and distance-transform cost proportional to each
/// region's own size, not the whole photo.
struct ComponentMask {
    let originX: Int
    let originY: Int
    let width: Int
    let height: Int
    let bits: [Bool]

    init(components: ConnectedComponents, componentId: Int) {
        let box = components.boundingBoxes[componentId]
        let w = box.maxX - box.minX + 1
        let h = box.maxY - box.minY + 1
        var localBits = [Bool](repeating: false, count: w * h)

        for y in 0..<h {
            let sourceRow = (box.minY + y) * components.width
            let destRow = y * w
            for x in 0..<w {
                localBits[destRow + x] = components.componentIds[sourceRow + box.minX + x] == componentId
            }
        }

        originX = box.minX
        originY = box.minY
        width = w
        height = h
        bits = localBits
    }

    @inline(__always)
    func contains(x: Int, y: Int) -> Bool {
        guard x >= 0, x < width, y >= 0, y < height else { return false }
        return bits[y * width + x]
    }
}
