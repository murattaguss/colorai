import SwiftData
import SwiftUI

/// App entry point: a library grid of saved artwork plus the "+" button that starts the
/// new-puzzle flow. Owns the single `RevenueCatPurchaseManager` instance for the whole
/// app session and hands it down to both the generator flow and the paywall.
public struct HomeView: View {
    @Query(sort: \LocalArtwork.createdAt, order: .reverse) private var artworks: [LocalArtwork]

    @StateObject private var purchaseManager = RevenueCatPurchaseManager()
    @State private var showGenerator = false

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                if artworks.isEmpty {
                    emptyState
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 16) {
                        ForEach(artworks) { artwork in
                            NavigationLink(value: artwork) {
                                ArtworkCard(artwork: artwork)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("ColorAI")
            .navigationDestination(for: LocalArtwork.self) { artwork in
                GameContainerView(artwork: artwork)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showGenerator = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                    }
                    .accessibilityLabel("New Puzzle")
                }
            }
            .sheet(isPresented: $showGenerator) {
                PuzzleGeneratorView(purchaseManager: purchaseManager) { _ in
                    showGenerator = false
                }
            }
            .task {
                purchaseManager.configure()
                await purchaseManager.refreshEntitlements()
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("Turn a photo into a paint-by-numbers puzzle")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Tap the + button to get started.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
        .padding(.horizontal, 32)
    }
}

private struct ArtworkCard: View {
    let artwork: LocalArtwork

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                thumbnail
                if artwork.isComplete {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                        .padding(6)
                        .background(.thinMaterial, in: Circle())
                        .padding(6)
                }
            }
            Text(artwork.title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            ProgressView(value: artwork.completionFraction)
                .tint(Color.accentColor)
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let data = artwork.thumbnailData, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        } else {
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(white: 0.9))
                .aspectRatio(1, contentMode: .fill)
        }
    }
}
