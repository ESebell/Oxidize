import SwiftUI

/// Alternates between the start and end photo of an exercise.
/// Shows nothing when the exercise has no photos or they cannot be loaded.
struct ExerciseImageView: View {
    let urls: [URL]
    var height: CGFloat = 150

    @State private var showSecond = false

    var body: some View {
        if urls.count == 2 {
            ZStack {
                photo(urls[0]).opacity(showSecond ? 0 : 1)
                photo(urls[1]).opacity(showSecond ? 1 : 0)
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1.2))
                    withAnimation(.easeInOut(duration: 0.25)) { showSecond.toggle() }
                }
            }
        }
    }

    private func photo(_ url: URL) -> some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
    }
}

extension Exercise {
    /// Photos from the bundled database, matched by name (also works for older routines).
    var libraryImageURLs: [URL] {
        ExerciseLibrary.find(name: name)?.imageURLs ?? []
    }
}
