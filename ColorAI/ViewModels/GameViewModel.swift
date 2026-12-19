import CoreGraphics
import Foundation
import Observation
import SwiftData

/// State of one puzzle being played: filled regions, selected color and completion. The canvas
/// and container views both use it.
@MainActor
@Observable
public final class GameViewModel {
    public let puzzle: PuzzleDTO
    private let artwork: LocalArtwork?
    private var modelContext: ModelContext?

    public private(set) var filledRegionIds: Set<Int>
    public var selectedColorIndex: Int?
    public var showCompletionCelebration: Bool = false

    public init(puzzle: PuzzleDTO, artwork: LocalArtwork? = nil, modelContext: ModelContext? = nil) {
        self.puzzle = puzzle
        self.artwork = artwork
        self.modelContext = modelContext
        self.filledRegionIds = artwork?.decodedProgress() ?? []
        self.selectedColorIndex = puzzle.palette.first?.index
    }

    /// ModelContext can't be passed in the view's init, so the view sets it in onAppear.
    public func attachModelContext(_ context: ModelContext) {
        modelContext = context
    }

    public var totalRegionCount: Int { puzzle.regions.count }
    public var filledRegionCount: Int { filledRegionIds.count }

    public var completionFraction: Double {
        guard totalRegionCount > 0 else { return 0 }
        return Double(filledRegionCount) / Double(totalRegionCount)
    }

    public var isComplete: Bool {
        totalRegionCount > 0 && filledRegionCount == totalRegionCount
    }

    public func isRegionFilled(_ region: RegionDTO) -> Bool {
        filledRegionIds.contains(region.id)
    }

    /// Share of this color's regions that are filled. Used for the checkmark on the palette.
    public func completionFraction(forColorIndex colorIndex: Int) -> Double {
        let regionsForColor = puzzle.regions(forColorIndex: colorIndex)
        guard !regionsForColor.isEmpty else { return 1 }
        let filledCount = regionsForColor.filter { filledRegionIds.contains($0.id) }.count
        return Double(filledCount) / Double(regionsForColor.count)
    }

    /// Handles a tap that is already in puzzle coordinates: fills the region if the color
    /// matches, saves progress and returns the tapped region.
    @discardableResult
    public func handleTap(at point: CGPoint) -> RegionDTO? {
        guard let region = HitTestEngine.firstRegion(at: point, in: puzzle.regions, polygon: { $0.cgPolygon }) else {
            return nil
        }
        guard let selectedColorIndex else { return region }

        guard region.colorIndex == selectedColorIndex else {
            HapticsManager.shared.incorrectColorTapped()
            return region
        }

        guard !filledRegionIds.contains(region.id) else { return region }

        filledRegionIds.insert(region.id)
        HapticsManager.shared.regionFilled()
        persistProgress()

        if isComplete {
            HapticsManager.shared.puzzleCompleted()
            showCompletionCelebration = true
        }

        return region
    }

    public func selectColor(_ colorIndex: Int) {
        guard selectedColorIndex != colorIndex else { return }
        selectedColorIndex = colorIndex
        HapticsManager.shared.paletteSelectionChanged()
    }

    /// Moves to the next color when the current one is finished.
    public func advanceToNextUnfinishedColorIfNeeded() {
        guard let selectedColorIndex, completionFraction(forColorIndex: selectedColorIndex) >= 1 else { return }
        if let next = puzzle.palette.first(where: { completionFraction(forColorIndex: $0.index) < 1 }) {
            self.selectedColorIndex = next.index
        }
    }

    private func persistProgress() {
        artwork?.updateProgress(filledRegionIds: filledRegionIds)
        try? modelContext?.save()
    }
}
