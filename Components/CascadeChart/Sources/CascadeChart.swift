import SwiftUI
import UIKit

/// A labeled column in a CascadeChart. A missing value reserves an empty track.
public struct CascadeBar {
    /// A short category or day label.
    public let label: String
    /// A nonnegative quantity or nil for an unavailable observation.
    public let value: Double?

    /// Invalid quantities are treated as missing.
    public init(_ label: String, value: Double?) {
        self.label = label
        self.value = value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }
}

/// A series of rounded columns that can be tapped or scrubbed horizontally.
public struct CascadeChart: View {
    private let bars: [CascadeBar]
    @Binding private var selection: Int
    private let capacity: Double
    private let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.layoutDirection) private var direction
    @State private var revealed = false
    @State private var feedback = UISelectionFeedbackGenerator()

    /// Bind the selected array index. The chart expands its scale to fit all
    /// observations, using minimumMaximum as the lower bound for that scale.
    public init(_ bars: [CascadeBar], selection: Binding<Int>,
                minimumMaximum: Double = 0, tint: Color = .orange) {
        self.bars = bars
        self._selection = selection
        self.tint = tint
        capacity = max(minimumMaximum.isFinite ? minimumMaximum : 0, bars.compactMap(\.value).max() ?? 0)
    }

    public var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(spacing: 8) {
                    ForEach(bars.indices, id: \.self) { index in
                        Button { select(index) } label: {
                            HStack {
                                Text(bars[index].label)
                                Spacer()
                                Text(bars[index].value?.formatted() ?? "—")
                            }
                            .padding(12)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .foregroundColor(.primary)
                        .background(selection == index ? tint.opacity(0.22) : Color.primary.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 14))
                        .buttonStyle(.plain)
                        .disabled(bars[index].value == nil)
                        .accessibilityAddTraits(selection == index ? .isSelected : [])
                    }
                }
            } else if !bars.isEmpty {
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        ForEach(bars.indices, id: \.self) { index in
                            column(index)
                        }
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { drag in
                        guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                        let x = drag.location.x / max(1, proxy.size.width)
                        let unit = direction == .rightToLeft ? 1 - x : x
                        select(min(bars.count - 1, max(0, Int(unit * CGFloat(bars.count)))))
                    })
                }
                .frame(minHeight: 180, idealHeight: 300)
            }
        }
        .onAppear { revealed = true }
        .onDisappear { revealed = false }
    }

    private func column(_ index: Int) -> some View {
        let item = bars[index]
        let active = index == selection && item.value != nil
        let color = active ? tint : Color.primary.opacity(0.22)
        let amount = capacity > 0 ? (item.value ?? 0) / capacity : 0
        return Button { select(index) } label: {
            VStack(spacing: 9) {
                Text(item.label)
                    .font(.system(.caption, design: .rounded).bold())
                    .foregroundColor(active ? tint : .primary)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(tint.opacity(active ? 0.16 : 0), in: Capsule())
                GeometryReader { proxy in
                    let fraction = revealed || reduced ? amount : 0
                    let height = max(0, proxy.size.height - 24) * fraction
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.045))
                        RoundedRectangle(cornerRadius: 9)
                            .fill(LinearGradient(colors: [color, color.opacity(active ? 0.67 : 0.42)],
                                                 startPoint: .top, endPoint: .bottom))
                            .overlay(alignment: .top) {
                                if active { Capsule().fill(.white.opacity(0.55)).frame(height: 2).padding(.horizontal, 6) }
                            }
                            .frame(height: height)
                            .clipped()
                        if let value = item.value {
                            Text(value.formatted())
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(active ? tint : .primary)
                                .opacity(active ? 1 : 0.8)
                                .offset(y: -height - 5)
                                .opacity(revealed || reduced ? 1 : 0)
                        }
                    }
                    .animation(reduced ? nil : .easeOut(duration: 0.48).delay(Double(min(index, 9)) * 0.055),
                               value: revealed)
                    .animation(reduced ? nil : .easeOut(duration: 0.27), value: amount)
                    .animation(reduced ? nil : .easeOut(duration: 0.14), value: active)
                }
            }
            .padding(.horizontal, 3)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(item.value == nil)
        .accessibilityLabel(Text(item.label))
        .accessibilityValue(Text(item.value?.formatted() ?? "—"))
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func select(_ index: Int) {
        guard bars.indices.contains(index), bars[index].value != nil, selection != index else { return }
        selection = index
        feedback.selectionChanged()
    }
}
