import Foundation
import Observation
import SwiftData
import UIKit

/// Drives the "new puzzle" flow end to end: photo pick -> hard paywall gate -> on-device
/// generation -> persisted `LocalArtwork`. `stage` is the single source of truth the view
/// switches on, so the paywall sheet and progress spinner never fall out of sync with
/// what's actually happening.
@MainActor
@Observable
public final class PuzzleGeneratorViewModel {
    public enum Stage: Equatable {
        case idle
        case photoSelected
        case paywall
        case generating
        case failed(String)
    }

    public var stage: Stage = .idle
    public var selectedImage: UIImage?
    public private(set) var generatedArtwork: LocalArtwork?

    private let generationService: PuzzleGenerationService
    private let purchaseManager: any EntitlementProviding
    private var modelContext: ModelContext?

    public init(generationService: PuzzleGenerationService, purchaseManager: any EntitlementProviding) {
        self.generationService = generationService
        self.purchaseManager = purchaseManager
    }

    public func attachModelContext(_ context: ModelContext) {
        modelContext = context
    }

    /// Takes already-loaded image bytes rather than a `PhotosPickerItem`: unwrapping the
    /// picker's item is the view's job, which keeps this view model free of any PhotosUI /
    /// SwiftUI dependency and testable with plain `Data`.
    public func loadImage(from data: Data?) {
        guard let data, let image = UIImage(data: data) else {
            stage = .failed("That photo couldn't be loaded. Please try another.")
            return
        }
        selectedImage = image
        stage = .photoSelected
    }

    /// The "Generate" button's entry point. Hard-gates on entitlement before doing
    /// anything else — presents the paywall instead of silently proceeding, matching the
    /// "user pays before AI processing triggered" rule.
    public func requestGeneration(title: String) async {
        guard selectedImage != nil else { return }

        guard purchaseManager.isEntitled else {
            stage = .paywall
            return
        }

        await performGeneration(title: title)
    }

    /// Called after a successful purchase from the paywall sheet to resume the flow the
    /// user was already in, without making them tap Generate a second time.
    public func resumeAfterPurchase(title: String) async {
        guard purchaseManager.isEntitled else { return }
        await performGeneration(title: title)
    }

    private func performGeneration(title: String) async {
        guard let selectedImage else { return }
        stage = .generating

        do {
            let puzzle = try await generationService.generatePuzzle(from: selectedImage, mode: .onDevice(.standard))
            guard let modelContext else {
                stage = .failed("Internal error: no storage context available.")
                return
            }
            guard let artwork = LocalArtwork.make(
                title: title,
                puzzle: puzzle,
                thumbnailData: selectedImage.jpegData(compressionQuality: 0.7),
                sourceImageData: selectedImage.jpegData(compressionQuality: 0.85)
            ) else {
                stage = .failed("The generated puzzle could not be saved.")
                return
            }

            modelContext.insert(artwork)
            try modelContext.save()

            generatedArtwork = artwork
            stage = .idle
        } catch {
            stage = .failed(error.localizedDescription)
        }
    }

    public func reset() {
        stage = .idle
        selectedImage = nil
        generatedArtwork = nil
    }
}
