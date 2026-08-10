import SwiftData
import SwiftUI

/// The full play screen: progress tracker, the paint canvas, a horizontally scrollable
/// palette selector, and a celebration modal on completion.
public struct GameContainerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel: GameViewModel
    private let artwork: LocalArtwork

    public init(artwork: LocalArtwork) {
        self.artwork = artwork
        let puzzle = artwork.decodedPuzzle() ?? PuzzleDTO(width: 1, height: 1, palette: [], regions: [])
        _viewModel = State(initialValue: GameViewModel(puzzle: puzzle, artwork: artwork))
    }

    public var body: some View {
        VStack(spacing: 0) {
            progressHeader
            ColoringCanvasView(viewModel: viewModel)
                .clipped()
            paletteSelector
        }
        .background(Color(white: 0.94).ignoresSafeArea(edges: .bottom))
        .navigationTitle(artwork.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { viewModel.attachModelContext(modelContext) }
        .sheet(isPresented: $viewModel.showCompletionCelebration) {
            CompletionCelebrationView(artwork: artwork) {
                viewModel.showCompletionCelebration = false
                dismiss()
            }
            .presentationDetents([.medium])
        }
    }

    private var progressHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(viewModel.filledRegionCount) / \(viewModel.totalRegionCount) regions colored")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(viewModel.completionFraction * 100))%")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: viewModel.completionFraction)
                .tint(Color.accentColor)
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var paletteSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(viewModel.puzzle.palette) { swatch in
                    PaletteSwatchView(
                        swatch: swatch,
                        number: swatch.index + 1,
                        isSelected: viewModel.selectedColorIndex == swatch.index,
                        completionFraction: viewModel.completionFraction(forColorIndex: swatch.index)
                    )
                    .onTapGesture {
                        viewModel.selectColor(swatch.index)
                    }
                }
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }
}

private struct PaletteSwatchView: View {
    let swatch: ColorPaletteDTO
    let number: Int
    let isSelected: Bool
    let completionFraction: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(swatch.color)
                .frame(width: 44, height: 44)
                .overlay(
                    Circle()
                        .stroke(Color.primary, lineWidth: isSelected ? 3 : 0)
                        .padding(-3)
                )
                .opacity(completionFraction >= 1 ? 0.35 : 1)

            if completionFraction >= 1 {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
            } else {
                Text("\(number)")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(swatch.color.isLight ? .black.opacity(0.7) : .white)
            }
        }
        .animation(.easeOut(duration: 0.2), value: isSelected)
    }
}

private struct CompletionCelebrationView: View {
    let artwork: LocalArtwork
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "sparkles")
                .font(.system(size: 56))
                .foregroundStyle(.yellow)

            Text("Artwork Complete!")
                .font(.title2.weight(.bold))

            Text("\"\(artwork.title)\" is finished. Great work!")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(action: onDone) {
                Text("Done")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(32)
    }
}
