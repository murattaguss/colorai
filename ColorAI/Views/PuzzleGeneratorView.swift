import PhotosUI
import SwiftData
import SwiftUI

/// The "new puzzle" flow: pick a photo, name it, hit Generate. `Generate` routes through
/// `PuzzleGeneratorViewModel.requestGeneration`, which hard-gates on entitlement and
/// flips `stage` to `.paywall` instead of running the AI pipeline when the user isn't
/// subscribed — this view just reacts to `stage`, it never calls the generation service
/// directly.
public struct PuzzleGeneratorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel: PuzzleGeneratorViewModel
    @ObservedObject private var purchaseManager: RevenueCatPurchaseManager
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var title: String = "My Artwork"

    let onGenerated: (LocalArtwork) -> Void

    public init(purchaseManager: RevenueCatPurchaseManager, onGenerated: @escaping (LocalArtwork) -> Void) {
        self.onGenerated = onGenerated
        _purchaseManager = ObservedObject(wrappedValue: purchaseManager)
        _viewModel = State(initialValue: PuzzleGeneratorViewModel(
            generationService: PuzzleGenerationService(purchaseManager: purchaseManager),
            purchaseManager: purchaseManager
        ))
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                photoPreview

                TextField("Artwork title", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)

                PhotosPicker(selection: $photoPickerItem, matching: .images) {
                    Label(
                        viewModel.selectedImage == nil ? "Choose a Photo" : "Choose a Different Photo",
                        systemImage: "photo.on.rectangle"
                    )
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .buttonStyle(.bordered)
                .padding(.horizontal)

                Button {
                    Task { await viewModel.requestGeneration(title: resolvedTitle) }
                } label: {
                    Group {
                        if isGenerating {
                            ProgressView().tint(.white)
                        } else {
                            Text("Generate Puzzle").font(.headline)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.selectedImage == nil || isGenerating)
                .padding(.horizontal)

                if case .failed(let message) = viewModel.stage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer()
            }
            .padding(.top, 24)
            .navigationTitle("New Puzzle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear { viewModel.attachModelContext(modelContext) }
            .onChange(of: photoPickerItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    let data = try? await newItem.loadTransferable(type: Data.self)
                    viewModel.loadImage(from: data)
                }
            }
            .onChange(of: viewModel.generatedArtwork) { _, newArtwork in
                guard let newArtwork else { return }
                onGenerated(newArtwork)
                dismiss()
            }
            .sheet(isPresented: paywallBinding) {
                PaywallView(purchaseManager: purchaseManager) {
                    Task { await viewModel.resumeAfterPurchase(title: resolvedTitle) }
                }
            }
        }
    }

    private var resolvedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "My Artwork" : title
    }

    private var isGenerating: Bool {
        if case .generating = viewModel.stage { return true }
        return false
    }

    private var paywallBinding: Binding<Bool> {
        Binding(
            get: {
                if case .paywall = viewModel.stage { return true }
                return false
            },
            set: { isPresented in
                if !isPresented, case .paywall = viewModel.stage {
                    viewModel.stage = .idle
                }
            }
        )
    }

    @ViewBuilder
    private var photoPreview: some View {
        if let image = viewModel.selectedImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 260)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal)
        } else {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(white: 0.92))
                .frame(height: 260)
                .overlay(
                    Image(systemName: "photo")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                )
                .padding(.horizontal)
        }
    }
}
