import Foundation

/// Deterministic, dependency-free pseudo-random source so puzzle generation is
/// reproducible for the same photo and configuration (no `SystemRandomNumberGenerator`
/// seeding hooks are exposed by Swift, so a small explicit PRNG stands in for one).
struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { self.state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func nextUniform() -> Double {
        Double(next() >> 11) * (1.0 / 9007199254740992.0)
    }
}

/// K-means clustering over LAB samples (LAB, not RGB, so cluster distance approximates
/// perceptual color difference). Fitting runs on a bounded sample for speed; the fitted
/// centroids are then applied to every pixel in a single final pass.
enum KMeansQuantizer {
    static func quantize(
        labPixels: [LabColor],
        k: Int,
        maxIterations: Int = 12,
        sampleLimit: Int = 20_000,
        seed: UInt64 = 88_172_645_463_325_252
    ) -> (assignments: [Int], centroids: [LabColor]) {
        precondition(!labPixels.isEmpty, "cannot quantize an empty pixel set")
        let effectiveK = min(k, labPixels.count)
        var rng = SplitMix64(seed: seed)

        let sampleIndices: [Int]
        if labPixels.count > sampleLimit {
            let stride = Double(labPixels.count) / Double(sampleLimit)
            sampleIndices = (0..<sampleLimit).map { min(labPixels.count - 1, Int(Double($0) * stride)) }
        } else {
            sampleIndices = Array(labPixels.indices)
        }
        let samples = sampleIndices.map { labPixels[$0] }

        var centroids = kMeansPlusPlusInit(samples: samples, k: effectiveK, rng: &rng)
        var sampleAssignments = [Int](repeating: 0, count: samples.count)

        for _ in 0..<maxIterations {
            var changed = false
            for i in 0..<samples.count {
                let nearest = nearestCentroidIndex(samples[i], centroids)
                if sampleAssignments[i] != nearest {
                    sampleAssignments[i] = nearest
                    changed = true
                }
            }

            var sums = [LabColor](repeating: LabColor(l: 0, a: 0, b: 0), count: centroids.count)
            var counts = [Int](repeating: 0, count: centroids.count)
            for i in 0..<samples.count {
                let c = sampleAssignments[i]
                sums[c].l += samples[i].l
                sums[c].a += samples[i].a
                sums[c].b += samples[i].b
                counts[c] += 1
            }
            for c in 0..<centroids.count where counts[c] > 0 {
                centroids[c] = LabColor(
                    l: sums[c].l / Double(counts[c]),
                    a: sums[c].a / Double(counts[c]),
                    b: sums[c].b / Double(counts[c])
                )
            }

            if !changed { break }
        }

        var assignments = [Int](repeating: 0, count: labPixels.count)
        for i in 0..<labPixels.count {
            assignments[i] = nearestCentroidIndex(labPixels[i], centroids)
        }
        return (assignments, centroids)
    }

    private static func nearestCentroidIndex(_ color: LabColor, _ centroids: [LabColor]) -> Int {
        var bestIndex = 0
        var bestDistance = Double.greatestFiniteMagnitude
        for (index, centroid) in centroids.enumerated() {
            let dl = color.l - centroid.l
            let da = color.a - centroid.a
            let db = color.b - centroid.b
            let distance = dl * dl + da * da + db * db
            if distance < bestDistance {
                bestDistance = distance
                bestIndex = index
            }
        }
        return bestIndex
    }

    /// k-means++ seeding: pick the first centroid uniformly, then repeatedly pick the next
    /// centroid with probability proportional to its squared distance from the nearest
    /// existing centroid. This avoids the poor convergence and empty clusters that plain
    /// random seeding tends to produce on photographic color distributions.
    private static func kMeansPlusPlusInit(samples: [LabColor], k: Int, rng: inout SplitMix64) -> [LabColor] {
        var centroids: [LabColor] = []
        centroids.reserveCapacity(k)
        centroids.append(samples[Int(rng.nextUniform() * Double(samples.count)) % samples.count])

        var distances = [Double](repeating: .greatestFiniteMagnitude, count: samples.count)
        while centroids.count < k {
            let latest = centroids[centroids.count - 1]
            for i in 0..<samples.count {
                let dl = samples[i].l - latest.l
                let da = samples[i].a - latest.a
                let db = samples[i].b - latest.b
                let d = dl * dl + da * da + db * db
                if d < distances[i] { distances[i] = d }
            }

            let totalWeight = distances.reduce(0, +)
            guard totalWeight > 0 else {
                centroids.append(samples[Int(rng.nextUniform() * Double(samples.count)) % samples.count])
                continue
            }

            var target = rng.nextUniform() * totalWeight
            var chosenIndex = samples.count - 1
            for i in 0..<samples.count {
                target -= distances[i]
                if target <= 0 { chosenIndex = i; break }
            }
            centroids.append(samples[chosenIndex])
        }
        return centroids
    }
}
