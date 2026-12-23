import SwiftUI
import FloatingTabs

struct FloatingTabsExample: View {
    @State private var selected = 0
    private let skies: [[Color]] = [
        [.orange, .pink, .indigo],
        [.cyan, .blue, .indigo],
        [.indigo, .purple, .black]
    ]

    var body: some View {
        LinearGradient(
            colors: skies[selected],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
        .safeAreaInset(edge: .bottom) {
            FloatingTabs([
                FloatingTab("Dawn", systemImage: "sunrise.fill", id: 0),
                FloatingTab("Noon", systemImage: "sun.max.fill", id: 1),
                FloatingTab("Night", systemImage: "moon.stars.fill", id: 2)
            ], selection: $selected)
            .padding(.bottom, 12)
        }
    }
}
