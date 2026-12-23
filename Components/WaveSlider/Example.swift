import SwiftUI
import WaveSlider

struct WaveSliderExample: View {
    @State private var frequency = 97.3

    var body: some View {
        VStack {
            Text(frequency, format: .number.precision(.fractionLength(1)))
            WaveSlider(value: $frequency, in: 87.9...107.9, step: 0.2, tint: .orange)
                .accessibilityLabel("Frequency in megahertz")
        }
        .padding()
    }
}
