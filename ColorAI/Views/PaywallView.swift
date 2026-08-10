import SwiftUI

/// Hard paywall: presented whenever `PuzzleGeneratorViewModel` detects an inactive
/// subscription, before any pixel of AI processing runs. Generic over
/// `EntitlementProviding` so it works against either the real RevenueCat manager or a
/// test double without depending on the concrete RevenueCat SDK types.
public struct PaywallView<PurchaseManager: EntitlementProviding>: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var purchaseManager: PurchaseManager

    @State private var isPurchasing = false
    @State private var isRestoring = false
    @State private var errorMessage: String?
    @State private var showError = false

    let onUnlocked: () -> Void

    public init(purchaseManager: PurchaseManager, onUnlocked: @escaping () -> Void) {
        self.purchaseManager = purchaseManager
        self.onUnlocked = onUnlocked
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                header
                featureList
                Spacer()
                purchaseControls
            }
            .padding(24)
            .navigationTitle("ColorAI Premium")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task {
                await purchaseManager.loadOfferings()
            }
            .alert("Something went wrong", isPresented: $showError) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "paintpalette.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)
            Text("Turn any photo into a paint-by-numbers masterpiece")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
        }
    }

    private var featureList: some View {
        VStack(alignment: .leading, spacing: 14) {
            featureRow(icon: "wand.and.stars", text: "Unlimited AI-generated puzzles from your own photos")
            featureRow(icon: "paintbrush.pointed.fill", text: "Every difficulty level, from simple to highly detailed")
            featureRow(icon: "square.stack.3d.up.fill", text: "Unlimited saved artwork, always available offline")
            featureRow(icon: "sparkles", text: "New features as soon as they ship")
        }
    }

    private func featureRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
            Text(text)
                .font(.subheadline)
            Spacer()
        }
    }

    private var purchaseControls: some View {
        VStack(spacing: 12) {
            Button {
                Task { await purchase() }
            } label: {
                Group {
                    if isPurchasing {
                        ProgressView().tint(.white)
                    } else {
                        Text(purchaseTitle).font(.headline)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
            }
            .buttonStyle(.borderedProminent)
            .disabled(isPurchasing || purchaseManager.isLoadingOffering)

            Button {
                Task { await restore() }
            } label: {
                if isRestoring {
                    ProgressView()
                } else {
                    Text("Restore Purchases").font(.subheadline)
                }
            }
            .disabled(isRestoring)

            Text("Cancel anytime in Settings. Payment is charged to your Apple ID at confirmation of purchase.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var purchaseTitle: String {
        if let price = purchaseManager.weeklyPriceString {
            return "Subscribe — \(price) / week"
        }
        return "Subscribe — $2.99 / week"
    }

    private func purchase() async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            try await purchaseManager.purchaseWeeklyPlan()
            if purchaseManager.isEntitled {
                onUnlocked()
                dismiss()
            }
        } catch PurchaseError.userCancelled {
            // No-op: the user backed out of the sheet intentionally.
        } catch {
            present(error)
        }
    }

    private func restore() async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await purchaseManager.restorePurchases()
            if purchaseManager.isEntitled {
                onUnlocked()
                dismiss()
            } else {
                present(message: "No active subscription was found for this Apple ID.")
            }
        } catch {
            present(error)
        }
    }

    private func present(_ error: Error) {
        present(message: error.localizedDescription)
    }

    private func present(message: String) {
        errorMessage = message
        showError = true
    }
}
