import CoreGraphics
import Foundation
import UIKit

/// Which engine performs generation. `onDevice` is the zero-cost default; `cloud` is an
/// optional higher-fidelity path that costs the developer money per call. Both cases are
/// routed through the same entitlement check in `PuzzleGenerationService`, so there is no
/// path in this type that does real work — on-device or over the network — without an
/// active subscription.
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

/// The single choke point between "user tapped Generate" and any AI processing. Rule 2's
/// hard paywall ("API calls are NEVER executed unless entitlement is active") is enforced
/// here, once, rather than scattered across call sites that could drift out of sync.
@MainActor
public final class PuzzleGenerationService {
    private let purchaseManager: any EntitlementProviding
    private let backendClient: BackendAPIClient?

    public init(purchaseManager: any EntitlementProviding, backendBaseURL: URL? = nil) {
        self.purchaseManager = purchaseManager
        self.backendClient = backendBaseURL.map { BackendAPIClient(baseURL: $0) }
    }

    public func generatePuzzle(from image: UIImage, mode: PuzzleGenerationMode) async throws -> PuzzleDTO {
        guard purchaseManager.isEntitled else {
            throw PuzzleGenerationServiceError.entitlementRequired
        }

        switch mode {
        case .onDevice(let configuration):
            return try await runOnDevice(image: image, configuration: configuration)

        case .cloud:
            guard let backendClient else {
                // No backend configured for this build: fall back to the zero-cost
                // on-device engine instead of failing the user's request outright.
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
