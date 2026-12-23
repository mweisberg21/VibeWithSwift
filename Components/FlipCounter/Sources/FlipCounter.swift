import SwiftUI

/// A nonnegative count with a color reveal and independent rolling digits.
public struct FlipCounter: View {
    private let count: Int
    private let symbol: String?
    private let tint: Color
    @State private var previous: Int
    @Environment(\.accessibilityReduceMotion) private var reduced

    /// Optionally pass a system image to fill when the count leaves zero.
    /// The surrounding font controls both the digits and the symbol.
    public init(_ count: Int, systemImage: String? = nil, tint: Color = .primary) {
        self.count = max(0, count)
        _previous = State(initialValue: max(0, count))
        symbol = systemImage
        self.tint = tint
    }

    public var body: some View {
        let digits = Array(String(count).reversed())
        let rising = count >= previous
        let gradient = LinearGradient(colors: [tint, tint.opacity(0.74)], startPoint: .top, endPoint: .bottom)
        HStack(spacing: 9) {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundColor(.secondary)
                    .overlay {
                        Image(systemName: symbol)
                            .foregroundStyle(gradient)
                            .mask(Rectangle().scaleEffect(y: count == 0 ? 0 : 1, anchor: .bottom))
                    }
            }
            HStack(spacing: 0) {
                ForEach(digits.indices.reversed(), id: \.self) { place in
                    ZStack {
                        Text(verbatim: String(digits[place]))
                            .id(digits[place])
                            .transition(reduced ? .identity : .asymmetric(
                                insertion: .move(edge: rising ? .bottom : .top).combined(with: .opacity),
                                removal: .move(edge: rising ? .top : .bottom).combined(with: .opacity)))
                    }
                    .clipped()
                }
            }
            .monospacedDigit()
            .foregroundStyle(count == 0 ? AnyShapeStyle(.secondary) : AnyShapeStyle(tint))
            .environment(\.layoutDirection, .leftToRight)
        }
        .fixedSize(horizontal: true, vertical: true)
        .animation(reduced ? nil : .spring(response: 0.42, dampingFraction: 0.84), value: count)
        .onChange(of: count) { previous = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(count.formatted()))
    }
}
