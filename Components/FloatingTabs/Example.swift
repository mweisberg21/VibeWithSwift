import SwiftUI
import FloatingTabs

struct FloatingTabsExample: View {
    @State private var selected = 0

    var body: some View {
        Text(selected == 0 ? "Dawn" : "Night")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom) {
                FloatingTabs([
                    FloatingTab("Dawn", systemImage: "sunrise.fill", id: 0),
                    FloatingTab("Night", systemImage: "moon.stars.fill", id: 1)
                ], selection: $selected)
            }
    }
}
