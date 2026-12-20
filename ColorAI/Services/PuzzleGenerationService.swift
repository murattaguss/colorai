import CoreGraphics
import Foundation
import UIKit

/// Which engine generates the puzzle. `onDevice` is the default and costs nothing to run;
/// `cloud` uses the backend, which has a per-request server cost. Both go through the
/// entitlement check in `PuzzleGenerationService`.
public enum PuzzleGenerationMode: Sendable {
    case onDevice(ImageQuantizationEngine.Configuration)
    case cloud
}

public enum PuzzleGenerationServiceError: Error, LocalizedError {
    case entitlementRequired
    case imageUnreadable

    public var errorDescription: String? {
        switch self {
        case .entitlementRequired:
            return "An active subscription is required to generate a puzzle."
        case .imageUnreadable:
            return "That photo could not be read. Please choose a different image."
        }
    }
}

/// Every puzzle generation goes through this class, so the subscription check lives in
/// one place: no on-device or backend work runs without an active entitlement.
@MainActor
public final class PuzzleGenerationService {
    private let purchaseManager: any EntitlementProviding
    private let backendClient: BackendAPIClient?

    public init(purchaseManager: any EntitlementProviding, backendBaseURL: URL? = nil) {
        self.purchaseManager = purchaseManager
        self.backendClient = backendBaseURL.map { BackendAPIClient(baseURL: $0) }
    }

    /// True when a backend URL was given, so `.cloud` will reach the server.
    public var hasBackend: Bool { backendClient != nil }

    public func generatePuzzle(from image: UIImage, mode: PuzzleGenerationMode) async throws -> PuzzleDTO {
        guard purchaseManager.isEntitled else {
            throw PuzzleGenerationServiceError.entitlementRequired
        }

        switch mode {
        case .onDevice(let configuration):
            return try await runOnDevice(image: image, configuration: configuration)

        case .cloud:
            guard let backendClient else {
                // No backend in this build, use the on-device engine.
                return try await runOnDevice(image: image, configuration: .standard)
            }
            return try await backendClient.generatePuzzle(from: image)
        }
    }

    private func runOnDevice(image: UIImage, configuration: ImageQuantizationEngine.Configuration) async throws -> PuzzleDTO {
        guard let cgImage = image.cgImage else {
            throw PuzzleGenerationServiceError.imageUnreadable
        }
        let engine = ImageQuantizationEngine(configuration: configuration)
        return try await engine.generatePuzzle(from: cgImage)
    }
}
