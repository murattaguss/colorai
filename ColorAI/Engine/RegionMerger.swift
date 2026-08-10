/// Reassigns pixels belonging to components smaller than `minPixels` to whichever
/// neighboring component shares the longest border with them. Run once before final
/// contour extraction so the puzzle never ships regions too small to tap or paint (a
/// single mis-clustered pixel would otherwise become its own unplayable region).
enum RegionMerger {
    static func mergeSmallComponents(
        components: ConnectedComponents,
        colorIndices: [Int],
        width: Int,
        height: Int,
        minPixels: Int
    ) -> [Int] {
        var result = colorIndices

        for componentId in 0..<components.componentColorIndex.count {
            guard components.componentPixelCount[componentId] < minPixels else { continue }
            let box = components.boundingBoxes[componentId]

            var neighborVotes: [Int: Int] = [:]
            for y in box.minY...box.maxY {
                let rowBase = y * width
                for x in box.minX...box.maxX where components.componentIds[rowBase + x] == componentId {
                    let index = rowBase + x
                    if x > 0 {
                        let n = components.componentIds[index - 1]
                        if n != componentId { neighborVotes[n, default: 0] += 1 }
                    }
                    if x < width - 1 {
                        let n = components.componentIds[index + 1]
                        if n != componentId { neighborVotes[n, default: 0] += 1 }
                    }
                    if y > 0 {
                        let n = components.componentIds[index - width]
                        if n != componentId { neighborVotes[n, default: 0] += 1 }
                    }
                    if y < height - 1 {
                        let n = components.componentIds[index + width]
                        if n != componentId { neighborVotes[n, default: 0] += 1 }
                    }
                }
            }

            guard let winningNeighbor = neighborVotes.max(by: { $0.value < $1.value })?.key else { continue }
            let newColor = components.componentColorIndex[winningNeighbor]

            for y in box.minY...box.maxY {
                let rowBase = y * width
                for x in box.minX...box.maxX where components.componentIds[rowBase + x] == componentId {
                    result[rowBase + x] = newColor
                }
            }
        }

        return result
    }
}
