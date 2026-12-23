import SwiftUI

/// A full-screen welcome surface. The app supplies its brand and real actions.
/// The rings follow the header and pause in the background or with Reduce Motion.
public struct RippleSignIn<Brand: View, Actions: View>: View {
    private let tint: Color
    private let brand: Brand
    private let actions: Actions
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var start: Date?

    /// Place a logo and title in the first closure and buttons in the second.
    /// The surface uses a dark color scheme to keep controls legible over the light.
    public init(tint: Color = .cyan, @ViewBuilder brand: () -> Brand,
                @ViewBuilder actions: () -> Actions) {
        self.tint = tint
        self.brand = brand()
        self.actions = actions()
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 28) {
                    Spacer(minLength: 0)
                    brand
                        .multilineTextAlignment(.center)
                        .anchorPreference(key: BrandBounds.self, value: .bounds) { $0 }
                        .opacity(start != nil || reduced ? 1 : 0)
                        .offset(y: start != nil || reduced ? 0 : 18)
                        .animation(reduced ? nil : .easeOut(duration: 0.48), value: start)
                    Spacer(minLength: 0)
                    VStack(spacing: 12) { actions }
                        .frame(maxWidth: 430)
                        .opacity(start != nil || reduced ? 1 : 0)
                        .offset(y: start != nil || reduced ? 0 : 36)
                        .animation(reduced ? nil : .spring(response: 0.58, dampingFraction: 0.86).delay(0.14),
                                   value: start)
                }
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .backgroundPreferenceValue(BrandBounds.self) { anchor in
                GeometryReader { background in
                    let frame = anchor.map { background[$0] } ?? .zero
                    let origin = CGPoint(x: frame.midX, y: frame.minY + min(frame.height / 2, 46))
                    TimelineView(.animation(minimumInterval: 1/30, paused: reduced || phase != .active || start == nil)) { clock in
                        let time = reduced ? 1.8 : max(0, clock.date.timeIntervalSince(start ?? clock.date))
                        RippleLight(tint: tint, time: time, center: origin)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onAppear { start = Date() }
        .onDisappear { start = nil }
    }
}

private struct BrandBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private struct RippleLight: View {
    let tint: Color
    let time: Double
    let center: CGPoint

    var body: some View {
        Canvas { c, size in
            let radius = max(1, min(size.width * 0.98, size.height * 0.66))
            let rect = Path(CGRect(origin: .zero, size: size))
            c.fill(rect, with: .radialGradient(Gradient(stops: [
                .init(color: .black, location: 0),
                .init(color: tint.opacity(0.46), location: 0.28),
                .init(color: tint.opacity(0.13), location: 0.59),
                .init(color: .black, location: 1)
            ]), center: center, startRadius: 0, endRadius: radius))
            c.blendMode = .plusLighter
            for index in 0..<28 {
                let unit = (Double(index) / 28 + time * 0.073).truncatingRemainder(dividingBy: 1)
                let wave = pow(0.5 + 0.5 * cos(2 * .pi * (unit * 3 - time * 0.66)), 7)
                let r = radius * unit
                let alpha = pow(sin(unit * .pi), 1.8)
                let arc = Path(ellipseIn: CGRect(x: center.x-r, y: center.y-r, width: r*2, height: r*2))
                let shine = Gradient(colors: [tint, .white, tint, tint.opacity(0.14), tint, .white, tint])
                let ink = GraphicsContext.Shading.conicGradient(shine, center: center,
                                                               angle: .radians(time * 0.54 + unit * 3))
                var layer = c
                layer.opacity = alpha * (0.08 + wave * 0.52)
                layer.stroke(arc, with: ink, lineWidth: 0.8 + wave * 1.4)
                layer.opacity *= 0.18
                layer.stroke(arc, with: ink, lineWidth: 4 + wave * 4)
            }
        }
    }
}
