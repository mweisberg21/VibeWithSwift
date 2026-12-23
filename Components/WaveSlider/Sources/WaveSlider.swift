import SwiftUI
import UIKit

/// A stepped, adjustable slider whose ticks swell under the finger.
/// The binding changes during the drag. Supply a descriptive accessibility label.
public struct WaveSlider: View {
    @Binding private var value: Double
    private let bounds: ClosedRange<Double>
    private let step: Double
    private let tint: Color
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    @GestureState private var finger: CGFloat?
    @State private var feedback = UISelectionFeedbackGenerator()

    /// A nonpositive step allows continuous dragging. Both endpoints are reachable.
    public init(value: Binding<Double>, in bounds: ClosedRange<Double> = 0...1,
                step: Double = 0, tint: Color = .primary) {
        self._value = value
        self.bounds = bounds
        self.step = step.isFinite ? max(step, 0) : 0
        self.tint = tint
    }

    private var span: Double { bounds.upperBound - bounds.lowerBound }
    private var position: Double {
        guard value.isFinite, span.isFinite, span > 0 else { return 0 }
        return min(1, max(0, (value - bounds.lowerBound) / span))
    }

    public var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width - 12)
            let count = min(61, max(13, Int(width / 10) + 1))
            let progress = finger ?? position
            WaveTrack(crest: progress, lift: finger == nil ? 0 : 1, count: count, tint: tint)
                .padding(.horizontal, 6)
                .animation(reduced || finger != nil ? nil : .spring(response: 0.38, dampingFraction: 0.84),
                           value: progress)
                .animation(reduced ? nil : .easeOut(duration: 0.16), value: finger == nil)
                .contentShape(Rectangle())
                .simultaneousGesture(gesture(width: width))
        }
        .frame(height: 72)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Value")
        .accessibilityValue(Text(value.formatted()))
        .accessibilityAdjustableAction { action in
            guard enabled, span.isFinite, span > 0 else { return }
            let delta = step > 0 ? step : span / 100
            switch action {
            case .increment: set(position + delta / span)
            case .decrement:
                let last = (ceil(span / delta) - 1) * delta
                set(position == 1 ? last / span : position - delta / span)
            @unknown default: break
            }
        }
    }

    private func gesture(width: CGFloat) -> some Gesture {
        func fraction(_ x: CGFloat) -> CGFloat {
            let unit = min(1, max(0, (x - 6) / width))
            return direction == .rightToLeft ? 1 - unit : unit
        }
        return DragGesture(minimumDistance: 0)
            .updating($finger) { drag, state, _ in
                if abs(drag.translation.width) > abs(drag.translation.height) {
                    state = fraction(drag.location.x)
                }
            }
            .onChanged { drag in
                if abs(drag.translation.width) > abs(drag.translation.height) {
                    set(fraction(drag.location.x))
                }
            }
            .onEnded { drag in
                if abs(drag.translation.height) < 8 || abs(drag.translation.width) > abs(drag.translation.height) {
                    set(fraction(drag.location.x))
                }
            }
    }

    private func set(_ unit: Double) {
        guard enabled, span.isFinite, span > 0 else { return }
        let raw = min(1, max(0, unit)) * span
        var offset = raw
        if step > 0 {
            let nearest = (raw / step).rounded() * step
            offset = abs(nearest - raw) < span - raw ? nearest : span
        }
        let next = min(bounds.upperBound, bounds.lowerBound + offset)
        guard next != value else { return }
        value = next
        if step > 0 { feedback.selectionChanged() }
    }
}

private struct WaveTrack: View, Animatable {
    nonisolated var crest: CGFloat
    nonisolated var lift: CGFloat
    let count: Int
    let tint: Color
    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(crest, lift) }
        set { crest = newValue.first; lift = newValue.second }
    }

    var body: some View {
        Canvas { context, size in
            let spacing = size.width / CGFloat(count - 1)
            for i in 0..<count {
                let distance = CGFloat(i) - crest * CGFloat(count - 1)
                let amplitude = exp(-distance * distance / (12 + 9 * lift))
                let width = 1.8 + 3.6 * amplitude
                let height = (i.isMultiple(of: 5) ? 13 : 8) + (25 + 18 * lift) * amplitude
                let rect = CGRect(x: CGFloat(i) * spacing - width / 2, y: (size.height - height) / 2,
                                  width: width, height: height)
                let path = Path(roundedRect: rect, cornerRadius: width / 2)
                context.fill(path, with: .color(.primary.opacity(0.35)))
                context.fill(path, with: .color(tint.opacity(sqrt(amplitude))))
            }
        }
        .flipsForRightToLeftLayoutDirection(true)
    }
}
