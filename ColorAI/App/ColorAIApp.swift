import SwiftData
import SwiftUI

@main
struct ColorAIApp: App {
    let modelContainer: ModelContainer

    init() {
        do {
            modelContainer = try ModelContainer(for: LocalArtwork.self)
        } catch {
            fatalError("Failed to initialize the local SwiftData store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
        }
        .modelContainer(modelContainer)
    }
}
