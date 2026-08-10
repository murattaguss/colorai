import Foundation
import SwiftData

/// A completed-or-in-progress puzzle persisted locally with SwiftData. The generated
/// `PuzzleDTO` and the player's fill progress are both stored as encoded JSON blobs
/// rather than modeled as SwiftData relationships — puzzles are immutable once generated
/// and read/written as a single unit, so a blob avoids the overhead (and migration
/// churn) of a fully relational region graph for data that's never queried piecemeal.
@Model
public final class LocalArtwork {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var createdAt: Date
    public var completedAt: Date?
    public var width: Int
    public var height: Int
    public var puzzleData: Data

    /// JSON-encoded `Set<Int>` of filled region ids.
    public var progressData: Data

    @Attribute(.externalStorage) public var thumbnailData: Data?
    @Attribute(.externalStorage) public var sourceImageData: Data?

    public init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        completedAt: Date? = nil,
        width: Int,
        height: Int,
        puzzleData: Data,
        progressData: Data = Data(),
        thumbnailData: Data? = nil,
        sourceImageData: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.width = width
        self.height = height
        self.puzzleData = puzzleData
        self.progressData = progressData
        self.thumbnailData = thumbnailData
        self.sourceImageData = sourceImageData
    }

    public var isComplete: Bool { completedAt != nil }

    public func decodedPuzzle() -> PuzzleDTO? {
        try? JSONDecoder().decode(PuzzleDTO.self, from: puzzleData)
    }

    public func decodedProgress() -> Set<Int> {
        (try? JSONDecoder().decode(Set<Int>.self, from: progressData)) ?? []
    }

    public func updateProgress(filledRegionIds: Set<Int>) {
        progressData = (try? JSONEncoder().encode(filledRegionIds)) ?? Data()
        if let puzzle = decodedPuzzle(), !puzzle.regions.isEmpty, filledRegionIds.count >= puzzle.regions.count {
            if completedAt == nil { completedAt = Date() }
        }
    }

    public var completionFraction: Double {
        guard let puzzle = decodedPuzzle(), !puzzle.regions.isEmpty else { return 0 }
        return Double(decodedProgress().count) / Double(puzzle.regions.count)
    }

    public static func make(title: String, puzzle: PuzzleDTO, thumbnailData: Data?, sourceImageData: Data?) -> LocalArtwork? {
        guard let encoded = try? JSONEncoder().encode(puzzle) else { return nil }
        return LocalArtwork(
            title: title,
            width: puzzle.width,
            height: puzzle.height,
            puzzleData: encoded,
            thumbnailData: thumbnailData,
            sourceImageData: sourceImageData
        )
    }
}
