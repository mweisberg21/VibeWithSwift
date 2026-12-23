import SwiftUI

/// A screen-sized container that carries a badge from a control into a detail sheet.
/// Insert the supplied badge once in your content. Toggle the binding from that
/// control, and supply a resizable image or scalable custom view for the badge.
public struct BadgeSheet<Content: View, Badge: View, Detail: View>: View {
    @Binding private var isPresented: Bool
    private let content: (AnyView) -> Content
    private let badge: Badge
    private let detail: Detail
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @AccessibilityFocusState private var closeFocused: Bool
    @GestureState private var pull: CGFloat = 0
    @State private var measured: CGFloat = 0

    /// Place this container at the root of the presenting screen.
    /// The detail scrolls when its content exceeds the available height.
    public init(isPresented: Binding<Bool>, @ViewBuilder content: @escaping (AnyView) -> Content,
                @ViewBuilder badge: () -> Badge, @ViewBuilder detail: () -> Detail) {
        _isPresented = isPresented
        self.content = content
        self.badge = badge()
        self.detail = detail()
    }

    private var animation: Animation? {
        reduced ? nil : .spring(response: 0.44, dampingFraction: 0.87)
    }

    public var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let badgeSize = min(92, max(25, height * 0.17))
            let detailHeight = min(max(0, height - 92 - badgeSize), measured == 0 ? 144 : measured)
            ZStack(alignment: .bottom) {
                content(AnyView(source))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .blur(radius: isPresented && !reduced ? 5 : 0)
                    .allowsHitTesting(!isPresented)
                    .accessibilityElement(children: .contain)
                    .accessibilityHidden(isPresented)
                if isPresented {
                    Color.black.opacity(0.42)
                        .ignoresSafeArea()
                        .onTapGesture { isPresented = false }
                        .accessibilityHidden(true)
                        .transition(.opacity)
                        .zIndex(1)
                    panel(badgeSize: badgeSize, detailHeight: detailHeight)
                        .transition(reduced ? .identity : .move(edge: .bottom).combined(with: .opacity))
                        .zIndex(2)
                }
            }
            // Resolve the source before moving the panel. Its entrance and first
            // layout pass must never shift the start of the badge's flight.
            .overlayPreferenceValue(BadgeOrigin.self) { origin in
                let side = isPresented ? badgeSize : 25
                let destination = CGPoint(x: proxy.size.width / 2,
                                          y: height - 12 - detailHeight - 16 - badgeSize / 2)
                if origin != nil || isPresented {
                    badge.frame(width: side, height: side)
                        .position(isPresented ? destination : origin.map { proxy[$0] } ?? destination)
                        .offset(y: isPresented && !reduced ? pull : 0)
                        .animation(pull == 0 ? animation : nil, value: pull)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
            .animation(animation, value: measured)
            .animation(animation, value: isPresented)
        }
        .onChange(of: isPresented) { closeFocused = $0 }
    }

    private var source: some View {
        Color.clear
            .frame(width: 25, height: 25)
            .anchorPreference(key: BadgeOrigin.self, value: .center) { $0 }
            .accessibilityHidden(true)
    }

    private func panel(badgeSize: CGFloat, detailHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .trailing) {
                Capsule().fill(.secondary.opacity(0.36)).frame(width: 36, height: 5)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.horizontal, 52)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(coordinateSpace: .global)
                        .updating($pull) { value, state, _ in state = max(0, value.translation.height) }
                        .onEnded { value in
                            if value.translation.height > 80 || value.predictedEndTranslation.height > 170 {
                                isPresented = false
                            }
                        })
                    .accessibilityHidden(true)
                Button { isPresented = false } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(Color.primary.opacity(0.08), in: Circle())
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .accessibilityFocused($closeFocused)
            }
            .padding(.horizontal, 10)
            Color.clear
                .frame(width: badgeSize, height: badgeSize)
                .padding(.bottom, 16)
                .accessibilityHidden(true)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    detail
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.bottom, 26)
                .background(GeometryReader { size in
                    Color.clear.preference(key: DetailHeight.self, value: size.size.height)
                })
            }
            .frame(height: detailHeight)
            .onPreferenceChange(DetailHeight.self) { measured = $0 }
        }
        .frame(maxWidth: 480)
        .background {
            let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
            if opaque {
                shape.fill(Color(uiColor: .secondarySystemBackground))
            } else {
                shape.fill(.regularMaterial)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(.primary.opacity(0.1)))
        .padding(12)
        .offset(y: reduced ? 0 : pull)
        .animation(pull == 0 ? animation : nil, value: pull)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { isPresented = false }
    }
}

private struct BadgeOrigin: PreferenceKey {
    static var defaultValue: Anchor<CGPoint>? { nil }
    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
        value = nextValue() ?? value
    }
}

private struct DetailHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
