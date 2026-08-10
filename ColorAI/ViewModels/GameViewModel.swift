import CoreGraphics
import Foundation
import Observation
import SwiftData

/// Drives a single in-progress puzzle: fill state, palette selection, and completion.
/// Owns no UI — `ColoringCanvasView` and `GameContainerView` both read from this and
/// call `handleTap`/`selectColor`, which keeps hit-testing and haptics logic in one
/// place shared by every surface that renders a puzzle.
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

    /// `ModelContext` isn't resolvable inside a view's custom `init`, so the container
    /// view attaches it once during `onAppear` instead.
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

    /// Fraction of a given color's regions already filled — drives the checkmark/dim
    /// state on the palette selector once a color has nothing left to paint.
    public func completionFraction(forColorIndex colorIndex: Int) -> Double {
        let regionsForColor = puzzle.regions(forColorIndex: colorIndex)
        guard !regionsForColor.isEmpty else { return 1 }
        let filledCount = regionsForColor.filter { filledRegionIds.contains($0.id) }.count
        return Double(filledCount) / Double(regionsForColor.count)
    }

    /// Resolves a tap already converted into puzzle-pixel space against the region list,
    /// applies fill + haptic feedback, and persists progress. Returns the tapped region
    /// (regardless of whether the fill succeeded) so the caller can drive tap-specific UI.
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

    /// Auto-advances the palette selection once the current color's regions are all
    /// filled, so play keeps flowing without a manual re-tap on the palette.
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
