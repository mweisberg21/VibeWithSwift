import SwiftUI
import OverflowRing

struct OverflowRingExample: View {
    @State private var progress = 0.84

    var body: some View {
        VStack {
            OverflowRing(progress: progress, tint: .mint) {
                Text(progress, format: .percent).font(.title.bold())
            }
            .frame(width: 210, height: 210)
            .accessibilityLabel("Funded")
            Button("Toggle matching funds") {
                progress = progress > 1 ? 0.84 : 1.24
            }
        }
    }
}
