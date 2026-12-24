import SwiftUI
import UIKit

public extension View {
    /// Expands an anchored, scrollable menu without resigning the current text field.
    ///
    /// Attach to the source button. Set the binding to false in each custom action.
    /// A KeyboardCameraButton manages its own presentation and dismissal. A tap
    /// outside the menu or an accessibility escape also dismisses it. The menu is
    /// presented on regular Liquid Glass on iOS 26 and later, with a material
    /// fallback on earlier releases and a solid surface for Reduce Transparency.
    ///
    /// The menu is hosted separately. Pass data and environment objects directly
    /// to the menu. Where UIKit cannot display it over the keys, it stays above them.
    func keyboardMenu<Menu: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: () -> Menu
    ) -> some View {
        background(MenuHost(isPresented: isPresented, menu: content()))
    }
}

private struct MenuHost<Menu: View>: View {
    @Binding var isPresented: Bool
    let menu: Menu
    @Environment(\.presentKeyboardCamera) private var dock
    @State private var picker: CameraRequest?
    @State private var standalone: CameraRequest?

    var body: some View {
        MenuSource(isPresented: $isPresented, menu: menu) { request in
            isPresented = false
            if let dock {
                var camera = request
                camera.back = { [menu = $isPresented] in menu.wrappedValue = true }
                camera.choosePhoto = { [picker = $picker] in picker.wrappedValue = request }
                dock(camera)
            } else {
                standalone = request
            }
        }
        .sheet(item: $picker) { CameraPhotoPicker(request: $0, presented: $picker) }
        .sheet(item: $standalone) { camera in
            CameraCard(request: camera, back: {
                standalone = nil
                isPresented = true
            }, choosePhoto: {
                standalone = nil
                picker = camera
            }, captured: { image in
                standalone = nil
                camera.onCapture(image)
            }, handle: { _ in EmptyView() })
        }
    }
}

private struct MenuSource<Menu: View>: UIViewRepresentable {
    @Binding var isPresented: Bool
    let menu: Menu
    let openCamera: @MainActor (CameraRequest) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeUIView(context: Context) -> Anchor {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.source = self
        anchor.update()
    }

    static func dismantleUIView(_ anchor: Anchor, coordinator: ()) {
        anchor.removeMenu()
    }

    final class Anchor: UIView {
        var source: MenuSource?
        private weak var candidate: UIWindow?
        private var appearedAt = Date.distantPast
        private weak var keyboard: UIWindow?
        private var bridge: MenuBridge?
        private var host: UIHostingController<MenuSurface<Menu>>?
        private var cleanup: Task<Void, Never>?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            candidate = nil
            keyboard = nil
            removeMenu()
            guard let window else { return }
            center.addObserver(self, selector: #selector(appeared), name: UIWindow.didBecomeVisibleNotification, object: nil)
            center.addObserver(self, selector: #selector(hidden), name: UIWindow.didBecomeHiddenNotification, object: nil)
            center.addObserver(self, selector: #selector(showing), name: UIResponder.keyboardWillShowNotification, object: nil)
            center.addObserver(self, selector: #selector(hiding), name: UIResponder.keyboardWillHideNotification, object: nil)
            center.addObserver(self, selector: #selector(deactivated), name: UIScene.willDeactivateNotification, object: window.windowScene)
            update()
        }

        // UIKit may announce a full-screen input window immediately before showing
        // the keyboard. Don't look up private classes or assume a numeric window level.
        @objc private func appeared(_ note: Notification) {
            guard let other = note.object as? UIWindow, matches(other) else { return }
            // A navigation transition can also show a short-lived window above
            // the input window. Keep the lower eligible surface in this batch.
            if let candidate, matches(candidate), Date().timeIntervalSince(appearedAt) < 1,
               candidate.windowLevel <= other.windowLevel { return }
            candidate = other
            appearedAt = Date()
        }

        private func matches(_ other: UIWindow) -> Bool {
            guard let window, let scene = window.windowScene, let input = other.windowScene else { return false }
            return input !== scene && input.session.role != .windowApplication
                && window.isKeyWindow && !other.isKeyWindow && !other.isHidden
                && other.windowLevel > .alert && input.screen.bounds == scene.screen.bounds
                && window.bounds == other.bounds && window.frame == other.frame
                && scene.coordinateSpace.bounds == scene.screen.bounds
        }

        @objc private func showing(_ note: Notification) {
            defer { candidate = nil }
            guard let candidate, Date().timeIntervalSince(appearedAt) < 1, matches(candidate),
                  note.userInfo?[UIResponder.keyboardIsLocalUserInfoKey] as? Bool == true,
                  let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
                  let screen = window?.windowScene?.screen, note.object as? UIScreen === screen,
                  frame.width == screen.bounds.width, frame.maxY == screen.bounds.maxY,
                  frame.height > 100 else { return }
            keyboard = candidate
        }

        @objc private func hidden(_ note: Notification) {
            guard let other = note.object as? UIWindow, other === keyboard else { return }
            keyboard = nil
            if bridge != nil {
                dismiss()
                removeMenu()
            }
        }

        @objc private func hiding(_ note: Notification) {
            guard note.object as? UIScreen === window?.windowScene?.screen else { return }
            candidate = nil
            keyboard = nil
            if bridge != nil { dismiss() }
        }

        @objc private func deactivated(_ note: Notification) {
            candidate = nil
            keyboard = nil
            dismiss()
            removeMenu()
        }

        private func dismiss() {
            if source?.isPresented == true { source?.isPresented = false }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            update()
        }

        func update() {
            guard let source, let window, !bounds.isEmpty else { return }
            guard source.isPresented || (host != nil && cleanup == nil) else { return }
            cleanup?.cancel()
            cleanup = nil
            let coversKeys = !UIAccessibility.isVoiceOverRunning && (keyboard.map(matches) ?? false)
            if source.isPresented, host != nil, coversKeys != (bridge != nil) { removeMenu() }
            let surface = MenuSurface(
                coversKeys: coversKeys,
                source: source, rect: convert(bounds, to: window),
                scheme: source.scheme, typeSize: source.typeSize, direction: source.direction
            )
            if let host {
                host.rootView = surface
            } else {
                let controller = UIHostingController(rootView: surface)
                controller.view.backgroundColor = .clear
                controller.view.accessibilityViewIsModal = true
                controller.view.frame = window.bounds
                controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                if coversKeys, let keyboard {
                    let relay = MenuBridge(frame: window.bounds)
                    relay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                    relay.menu = controller.view
                    window.addSubview(relay)
                    bridge = relay
                    keyboard.addSubview(controller.view)
                } else {
                    // Handles late attachment, non-docked input, and windowed layouts.
                    // Keep the entire scrolling menu inside the app's unobscured area.
                    window.addSubview(controller.view)
                }
                host = controller
            }
            host?.view.isUserInteractionEnabled = source.isPresented
            if !source.isPresented {
                if source.reduced {
                    removeMenu()
                } else {
                    cleanup = Task { [weak self] in
                        do { try await Task.sleep(nanoseconds: 220_000_000) } catch { return }
                        self?.removeMenu()
                    }
                }
            }
        }

        func removeMenu() {
            cleanup?.cancel()
            cleanup = nil
            bridge?.removeFromSuperview()
            bridge = nil
            host?.view.removeFromSuperview()
            host = nil
        }
    }
}

// UIKit delivers touches above the key plane to the app. Route those touches
// to the same SwiftUI buttons and scroll view as touches over the keys.
private final class MenuBridge: UIView {
    weak var menu: UIView?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        menu?.hitTest(point, with: event)
    }
}

private struct MenuSurface<Menu: View>: View {
    let coversKeys: Bool
    let source: MenuSource<Menu>
    let rect: CGRect
    let scheme: ColorScheme
    let typeSize: DynamicTypeSize
    let direction: LayoutDirection
    @State private var expanded = false
    @State private var naturalHeight: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let anchor = rect.offsetBy(dx: -origin.x, dy: -origin.y)
            let region = usableRegion(in: proxy, anchor: anchor)
            let width = max(0, min(typeSize.isAccessibilitySize ? 380 : 320, region.width - 24))
            let height = max(0, min(naturalHeight ?? 456, 456, region.height - 24))
            let leading = direction == .leftToRight ? anchor.minX : anchor.maxX - width
            let margin = min(28, (region.width - width) / 2)
            let x = min(max(region.minX + margin, leading), region.maxX - width - margin)
            let y = min(max(region.minY + 12, anchor.midY - height / 2), region.maxY - height - 12)
            let open = expanded && source.isPresented
            let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { source.isPresented = false }
                    .accessibilityHidden(true)
                actions
                    .frame(width: width, height: height)
                    .clipShape(shape)
                    .modifier(MenuGlass(shape: shape))
                    .scaleEffect(open || reduced ? 1 : 0.12)
                    .opacity(open ? 1 : 0)
                    .position(
                        x: open || reduced ? x + width / 2 : anchor.midX,
                        y: open || reduced ? y + height / 2 : anchor.midY
                    )
                    .animation(reduced ? nil : open
                        ? .spring(response: 0.29, dampingFraction: 0.81)
                        : .easeInOut(duration: 0.19), value: open)
                    .accessibilityAction(.escape) { source.isPresented = false }
            }
            .onAppear { expanded = true }
        }
        .ignoresSafeArea(coversKeys ? .keyboard : [])
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.dynamicTypeSize, typeSize)
        .environment(\.colorScheme, scheme)
    }

    private func usableRegion(in proxy: GeometryProxy, anchor: CGRect) -> CGRect {
        let bounds = CGRect(origin: .zero, size: proxy.size)
        if let fold = proxy.dockDivision {
            if fold.height > fold.width {
                let left = anchor.midX < fold.midX
                let region = left ? bounds.divided(atDistance: fold.minX, from: .minXEdge).slice
                    : bounds.divided(atDistance: fold.maxX, from: .minXEdge).remainder
                if region.width >= 180 { return region }
            } else {
                let upper = anchor.midY < fold.midY
                let region = upper ? bounds.divided(atDistance: fold.minY, from: .minYEdge).slice
                    : bounds.divided(atDistance: fold.maxY, from: .minYEdge).remainder
                if region.height >= 110 { return region }
            }
        }
        return bounds
    }

    private var actions: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) { source.menu }
                .padding(.vertical, 21)
                .frame(maxWidth: .infinity)
                .background {
                    GeometryReader { content in
                        Color.clear
                            .onAppear { naturalHeight = content.size.height }
                            .onChange(of: content.size.height) { naturalHeight = $0 }
                    }
                }
        }
        .environment(\.layoutDirection, direction)
        .environment(\.presentKeyboardCamera, source.openCamera)
    }
}

private struct MenuGlass: ViewModifier {
    let shape: RoundedRectangle
    @Environment(\.accessibilityReduceTransparency) private var opaque

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26, *), !opaque {
            // Isolate the menu from any glass container around the source button.
            GlassEffectContainer(spacing: 0) {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            content
                .background {
                    Group {
                        if opaque {
                            shape.fill(Color(uiColor: .secondarySystemBackground))
                        } else {
                            shape.fill(.regularMaterial)
                        }
                    }
                    .shadow(color: .black.opacity(0.15), radius: 16, y: 6)
                }
                .overlay(shape.strokeBorder(.primary.opacity(0.09), lineWidth: 0.6))
        }
    }
}
