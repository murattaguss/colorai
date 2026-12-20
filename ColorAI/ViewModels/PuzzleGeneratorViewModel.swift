import Foundation
import Observation
import SwiftData
import UIKit

/// New puzzle flow: pick photo, check subscription, generate on device, save as LocalArtwork.
/// The view switches on `stage`.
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

    /// Takes image data instead of a PhotosPickerItem so this class doesn't depend on PhotosUI.
    public func loadImage(from data: Data?) {
        guard let data, let image = UIImage(data: data) else {
            stage = .failed("That photo couldn't be loaded. Please try another.")
            return
        }
        selectedImage = image
        stage = .photoSelected
    }

    /// Called by the Generate button. Shows the paywall if there is no active subscription.
    public func requestGeneration(title: String) async {
        guard selectedImage != nil else { return }

        guard purchaseManager.isEntitled else {
            stage = .paywall
            return
        }

        await performGeneration(title: title)
    }

    /// Continues after a purchase so the user doesn't have to tap Generate again.
    public func resumeAfterPurchase(title: String) async {
        guard purchaseManager.isEntitled else { return }
        await performGeneration(title: title)
    }

    private func performGeneration(title: String) async {
        guard let selectedImage else { return }
        stage = .generating

        do {
            let mode: PuzzleGenerationMode = generationService.hasBackend ? .cloud : .onDevice(.standard)
            let puzzle = try await generationService.generatePuzzle(from: selectedImage, mode: mode)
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
