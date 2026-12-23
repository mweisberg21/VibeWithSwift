import SwiftUI
import FlipCounter

struct FlipCounterExample: View {
    @State private var count = 19

    var body: some View {
        VStack {
            FlipCounter(count, tint: .blue)
                .font(.largeTitle.bold())
            Stepper("Prints", value: $count, in: 0...99)
        }
        .padding()
    }
}
