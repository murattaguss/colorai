/// Result of splitting the color-index grid into 4-connected components. Bounding boxes are
/// computed during the flood fill.
struct ConnectedComponents {
    let width: Int
    let height: Int
    let componentIds: [Int]
    let componentColorIndex: [Int]
    let componentPixelCount: [Int]
    let boundingBoxes: [(minX: Int, minY: Int, maxX: Int, maxY: Int)]
}

enum ComponentLabeler {
    /// Flood fill with a stack instead of recursion, so large regions don't overflow the call
    /// stack.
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

/// Boolean mask of one component, cropped to its bounding box. `originX`/`originY` map it back
/// to canvas coordinates.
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
