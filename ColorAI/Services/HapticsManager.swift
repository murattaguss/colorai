import UIKit

/// Centralized haptic feedback so generators are prepared ahead of time (avoiding the
/// Taptic Engine's cold-start latency on the first fire) and every call site shares the
/// same tuned feedback styles.
@MainActor
public final class HapticsManager {
    public static let shared = HapticsManager()

    private let successImpact = UIImpactFeedbackGenerator(style: .medium)
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let notificationFeedback = UINotificationFeedbackGenerator()

    private init() {
        successImpact.prepare()
        selectionFeedback.prepare()
        notificationFeedback.prepare()
    }

    /// Fired when a tap correctly fills a region with its assigned color.
    public func regionFilled() {
        successImpact.impactOccurred()
        successImpact.prepare()
    }

    /// Fired when a tap targets a region with the wrong color selected.
    public func incorrectColorTapped() {
        notificationFeedback.notificationOccurred(.warning)
        notificationFeedback.prepare()
    }

    /// Fired on palette swatch selection.
    public func paletteSelectionChanged() {
        selectionFeedback.selectionChanged()
        selectionFeedback.prepare()
    }

    /// Fired when the puzzle reaches 100% completion.
    public func puzzleCompleted() {
        notificationFeedback.notificationOccurred(.success)
        notificationFeedback.prepare()
    }
}
