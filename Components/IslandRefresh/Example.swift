import SwiftUI
import IslandRefresh

struct Feed: View {
    @State private var count = 0

    var body: some View {
        ScrollView {
            Text("Pulls: \(count)")
        }
        .islandRefreshable {
            count += 1
        }
    }
}
