import SwiftUI
import CascadeChart

struct CascadeChartExample: View {
    @State private var hour = 1
    private let data = [
        CascadeBar("6a", value: 0.2),
        CascadeBar("8a", value: 1.4),
        CascadeBar("10a", value: 2.8),
        CascadeBar("12p", value: 4.1),
        CascadeBar("2p", value: nil)
    ]

    var body: some View {
        VStack {
            CascadeChart(data, selection: $hour, minimumMaximum: 4.5)
            if data.indices.contains(hour), let value = data[hour].value {
                Text(value, format: .number)
            }
        }
        .padding()
    }
}
