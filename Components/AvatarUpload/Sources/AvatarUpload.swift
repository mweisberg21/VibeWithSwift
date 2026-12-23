import SwiftUI

/// A circular image replacement with a luminous halo and a determinate progress arc.
/// The host app owns picking, transferring, error recovery and any actions.
public struct AvatarUpload<ID: Hashable, Content: View>: View {
    private let id: ID
    private let progress: Double?
    private let tint: Color
    private let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduced

    /// Change id when replacing the image. Set progress to nil to hide the ring,
    /// or a fraction between zero and one to show an active transfer.
    public init(id: ID, progress: Double?, tint: Color = .accentColor,
                @ViewBuilder content: () -> Content) {
        self.id = id
        self.progress = progress.flatMap { $0.isFinite ? min(1, max(0, $0)) : nil }
        self.tint = tint
        self.content = content()
    }

    public var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let line = max(2, size * 0.032)
            ZStack {
                Circle()
                    .stroke(AngularGradient(colors: [tint, tint.opacity(0.18), tint, tint.opacity(0.18), tint],
                                            center: .center), lineWidth: line * 2)
                    .blur(radius: size * 0.08)
                    .opacity(progress == nil ? 0.22 : 0.65)
                ZStack {
                    content
                        .frame(width: size * 0.83, height: size * 0.83)
                        .clipShape(Circle())
                        .id(id)
                        .transition(reduced ? .identity : .asymmetric(
                            insertion: .scale(scale: 0.78).combined(with: .opacity)
                                .animation(.spring(response: 0.38, dampingFraction: 0.77)),
                            removal: .scale(scale: 1.08).combined(with: .opacity)
                                .animation(.easeOut(duration: 0.15))))
                }
                .animation(reduced ? nil : .easeInOut(duration: 0.4), value: id)
                if let progress {
                    Circle().strokeBorder(tint.opacity(0.2), lineWidth: line)
                    Circle()
                        .inset(by: line / 2)
                        .trim(from: 0, to: progress)
                        .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(reduced ? nil : .linear(duration: 0.16), value: progress)
                        .id(id)
                }
            }
            .frame(width: size, height: size)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profile image")
        .accessibilityValue(Text(progress?.formatted(.percent) ?? ""))
    }
}
