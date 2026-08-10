import SwiftUI

/// High-performance region canvas. Rendering goes through a single `Canvas` pass rather
/// than one SwiftUI shape view per region, which is what keeps pan/zoom/tap interaction
/// smooth even with several hundred regions on screen.
public struct ColoringCanvasView: View {
    let viewModel: GameViewModel

    @State private var zoomScale: CGFloat = 1
    @State private var steadyZoomScale: CGFloat = 1
    @State private var panOffset: CGSize = .zero
    @State private var steadyPanOffset: CGSize = .zero

    private let minZoom: CGFloat = 1
    private let maxZoom: CGFloat = 6

    public init(viewModel: GameViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        GeometryReader { geometry in
            let viewSize = geometry.size

            Canvas { context, size in
                draw(context: context, size: size)
            }
            .background(Color(white: 0.94))
            .contentShape(Rectangle())
            .gesture(magnifyGesture(viewSize: viewSize))
            .simultaneousGesture(dragGesture(viewSize: viewSize))
            .onTapGesture { location in
                handleTap(at: location, viewSize: viewSize)
            }
        }
    }

    // MARK: - Drawing

    private func draw(context: GraphicsContext, size: CGSize) {
        guard fitScale(viewSize: size) > 0 else { return }

        // Largest-area-first so smaller/nested regions render on top of the larger
        // shape behind them instead of being painted over and hidden.
        let drawOrder = viewModel.puzzle.regions.sorted { $0.area > $1.area }
        let fontSize = min(26, max(9, 10 * zoomScale))

        for region in drawOrder {
            let path = path(for: region, viewSize: size)
            let isFilled = viewModel.isRegionFilled(region)
            let fillColor = isFilled ? paletteColor(for: region.colorIndex) : Color(white: 0.98)

            context.fill(path, with: .color(fillColor))
            context.stroke(path, with: .color(Color.black.opacity(0.35)), lineWidth: 1)

            guard !isFilled else { continue }
            let labelPoint = puzzleToView(region.labelPosition.cgPoint, viewSize: size)
            let text = Text("\(region.colorIndex + 1)")
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .foregroundColor(paletteColor(for: region.colorIndex).opacity(0.9))
            context.draw(text, at: labelPoint, anchor: .center)
        }
    }

    private func path(for region: RegionDTO, viewSize: CGSize) -> Path {
        var path = Path()
        let points = region.polygon.map { puzzleToView($0.cgPoint, viewSize: viewSize) }
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }

    private func paletteColor(for colorIndex: Int) -> Color {
        viewModel.puzzle.palette.first { $0.index == colorIndex }?.color ?? .gray
    }

    // MARK: - Gestures

    private func magnifyGesture(viewSize: CGSize) -> some Gesture {
        MagnificationGesture()
            .onChanged { value in
                zoomScale = min(maxZoom, max(minZoom, steadyZoomScale * value))
            }
            .onEnded { value in
                steadyZoomScale = min(maxZoom, max(minZoom, steadyZoomScale * value))
                zoomScale = steadyZoomScale
                clampPanOffset(viewSize: viewSize)
            }
    }

    private func dragGesture(viewSize: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                panOffset = CGSize(
                    width: steadyPanOffset.width + value.translation.width,
                    height: steadyPanOffset.height + value.translation.height
                )
            }
            .onEnded { value in
                steadyPanOffset = CGSize(
                    width: steadyPanOffset.width + value.translation.width,
                    height: steadyPanOffset.height + value.translation.height
                )
                panOffset = steadyPanOffset
                clampPanOffset(viewSize: viewSize)
            }
    }

    private func clampPanOffset(viewSize: CGSize) {
        let scale = fitScale(viewSize: viewSize) * zoomScale
        let contentWidth = CGFloat(viewModel.puzzle.width) * scale
        let contentHeight = CGFloat(viewModel.puzzle.height) * scale

        let maxOffsetX = max(0, (contentWidth - viewSize.width) / 2)
        let maxOffsetY = max(0, (contentHeight - viewSize.height) / 2)

        steadyPanOffset = CGSize(
            width: min(maxOffsetX, max(-maxOffsetX, steadyPanOffset.width)),
            height: min(maxOffsetY, max(-maxOffsetY, steadyPanOffset.height))
        )
        panOffset = steadyPanOffset
    }

    private func handleTap(at location: CGPoint, viewSize: CGSize) {
        let puzzlePoint = viewToPuzzle(location, viewSize: viewSize)
        viewModel.handleTap(at: puzzlePoint)
        viewModel.advanceToNextUnfinishedColorIfNeeded()
    }

    // MARK: - Coordinate transforms

    private func fitScale(viewSize: CGSize) -> CGFloat {
        guard viewModel.puzzle.width > 0, viewModel.puzzle.height > 0 else { return 1 }
        return min(viewSize.width / CGFloat(viewModel.puzzle.width), viewSize.height / CGFloat(viewModel.puzzle.height))
    }

    private func puzzleToView(_ point: CGPoint, viewSize: CGSize) -> CGPoint {
        let scale = fitScale(viewSize: viewSize) * zoomScale
        let contentWidth = CGFloat(viewModel.puzzle.width) * scale
        let contentHeight = CGFloat(viewModel.puzzle.height) * scale
        let originX = (viewSize.width - contentWidth) / 2 + panOffset.width
        let originY = (viewSize.height - contentHeight) / 2 + panOffset.height
        return CGPoint(x: originX + point.x * scale, y: originY + point.y * scale)
    }

    private func viewToPuzzle(_ point: CGPoint, viewSize: CGSize) -> CGPoint {
        let scale = fitScale(viewSize: viewSize) * zoomScale
        guard scale > 0 else { return .zero }
        let contentWidth = CGFloat(viewModel.puzzle.width) * scale
        let contentHeight = CGFloat(viewModel.puzzle.height) * scale
        let originX = (viewSize.width - contentWidth) / 2 + panOffset.width
        let originY = (viewSize.height - contentHeight) / 2 + panOffset.height
        return CGPoint(x: (point.x - originX) / scale, y: (point.y - originY) / scale)
    }
}
