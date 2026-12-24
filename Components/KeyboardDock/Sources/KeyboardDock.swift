import SwiftUI
import UIKit

public extension View {
    /// Presents a floating camera over this screen from a KeyboardCameraButton.
    /// Pass the same focus binding as the text field. If you also have a custom
    /// panel, use the overload with isPresented instead of stacking both.
    func keyboardDock(focused: FocusState<Bool>.Binding) -> some View {
        keyboardDock(isPresented: .constant(false), focused: focused) { EmptyView() }
    }

    /// Replaces the docked software keyboard with a SwiftUI panel below this screen.
    ///
    /// Apply to a flexible screen containing the field and its bottom bar. Pass the same
    /// focus binding as the field's `.focused(_:)`. Presenting the panel ends editing.
    /// Focusing the field again returns to typing. Setting `isPresented` to false or
    /// pulling down on the handle dismisses the panel without requesting focus.
    ///
    /// The panel receives the keyboard's last occupied space, including the bottom
    /// safe area. With no docked keyboard it uses a height relative to the window.
    func keyboardDock<Panel: View>(
        isPresented: Binding<Bool>,
        focused: FocusState<Bool>.Binding,
        @ViewBuilder panel: () -> Panel
    ) -> some View {
        modifier(Dock(isPresented: isPresented, focused: focused, panel: panel()))
    }
}

private struct Dock<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    @FocusState.Binding var focused: Bool
    let panel: Panel

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.layoutDirection) private var direction
    @Environment(\.scenePhase) private var phase
    @State private var measurement: Measurement?
    @State private var returning = false
    @State private var camera: CameraRequest?
    @State private var restorePanel = false
    @State private var restoreTyping = false

    @GestureState(reset: { _, transaction in
        if !UIAccessibility.isReduceMotionEnabled {
            transaction.animation = .spring(response: 0.32, dampingFraction: 0.85)
        }
    }) private var pull: CGFloat = 0

    private struct Measurement: Equatable {
        var size: CGSize
        var overlap: CGFloat
    }

    private var motion: Animation? {
        reduced ? nil : .spring(response: 0.36, dampingFraction: 0.88)
    }

    func body(content: Content) -> some View {
        // Compare the same screen with and without SwiftUI's keyboard safe area.
        // This excludes other scenes, floating keyboards and the home indicator.
        GeometryReader { available in
            GeometryReader { full in
                let overlap = max(0, full.size.height - available.size.height)
                let current = Measurement(size: full.size, overlap: overlap)
                let height = panelHeight(in: full.size, keyboard: overlap)
                let inset = full.safeAreaInsets.bottom
                let held = isPresented || returning

                content
                    .environment(\.presentKeyboardCamera, showCamera)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, held ? max(0, height - pull) : overlap)
                    .overlay(alignment: .bottom) {
                        if held {
                            tray(height: height + inset)
                                .offset(y: inset + pull)
                                .transition(reduced ? .opacity : .move(edge: .bottom))
                        }
                        if let request = camera {
                            cameraOverlay(request, in: full)
                                .frame(height: full.size.height + inset)
                                .offset(y: inset)
                                .transition(reduced ? .opacity : .scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                        }
                    }
                    .animation(motion, value: held)
                    .animation(motion, value: camera?.id)
                    .onAppear { update(current) }
                    .onChange(of: current) { update($0) }
                    .onChange(of: held) { if !$0 { update(current) } }
            }
            .ignoresSafeArea(.keyboard)
        }
        .onAppear { if isPresented { focused = false } }
        .onChange(of: isPresented) { presented in
            if presented {
                camera = nil
                returning = false
                focused = false
            }
        }
        .onChange(of: focused) { editing in
            if editing && camera != nil {
                camera = nil
            } else if editing && isPresented {
                // Leave the tray underneath the incoming keys until they cover it.
                returning = true
                isPresented = false
            } else if !editing {
                returning = false
            }
        }
        .task(id: returning) {
            guard returning else { return }
            // SwiftUI publishes the destination inset at the start of the keyboard
            // animation. Keep the panel behind the rising keys for the handoff.
            // A hardware keyboard may never change the safe area.
            do { try await Task.sleep(nanoseconds: reduced ? 0 : 260_000_000) } catch { return }
            returning = false
        }
        .onChange(of: phase) { if $0 == .background { camera = nil } }
        .onDisappear {
            camera = nil
            returning = false
            measurement = nil
        }
    }

    private func showCamera(_ request: CameraRequest) {
        if camera == nil {
            restoreTyping = focused
            restorePanel = isPresented
        }
        returning = false
        isPresented = false
        focused = false
        camera = request
    }

    private func dismissPanel() {
        camera = nil
        isPresented = false
        returning = false
    }

    private func cameraOverlay(_ request: CameraRequest, in proxy: GeometryProxy) -> some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { cancelCamera() }
                .accessibilityHidden(true)
            CameraCard(request: request, back: {
                cancelCamera()
                request.back()
            }, choosePhoto: {
                dismissPanel()
                request.choosePhoto()
            }, captured: { image in
                guard camera?.id == request.id else { return }
                dismissPanel()
                focused = restoreTyping
                request.onCapture(image)
            }, handle: { height in
                dragHandle(height: height)
            })
            .id(request.id)
            .padding(cameraMargins(in: proxy))
            .offset(y: pull)
            .accessibilityAction(.escape) { cancelCamera() }
        }
    }

    private func cancelCamera() {
        dismissPanel()
        isPresented = restorePanel
        focused = restoreTyping
    }

    private func cameraMargins(in proxy: GeometryProxy) -> EdgeInsets {
        var margins = EdgeInsets()
        guard let fold = proxy.dockDivision else { return margins }
        // Stay inside one usable region even when the host spans the fold.
        if fold.height > fold.width {
            let right = proxy.size.width - fold.maxX
            let useLeft = fold.minX >= right
            let width = proxy.size.width - max(fold.minX, right)
            if useLeft == (direction == .leftToRight) {
                margins.trailing = width
            } else {
                margins.leading = width
            }
        } else {
            let height = proxy.size.height + proxy.safeAreaInsets.bottom
            let below = height - fold.maxY
            if below >= 192 || below >= fold.minY {
                margins.top = fold.maxY
            } else {
                margins.bottom = height - fold.minY
            }
        }
        return margins
    }

    private func panelHeight(in size: CGSize, keyboard: CGFloat) -> CGFloat {
        if measurement?.size == size, let measurement { return measurement.overlap }
        if keyboard > 100 { return keyboard }
        return min(340, max(156, size.height * 0.4), max(0, size.height - 76))
    }

    private func update(_ current: Measurement) {
        if current.size != measurement?.size { measurement = nil }
        if current.overlap > 100 && (!isPresented || focused) { measurement = current }
    }

    private func tray(height: CGFloat) -> some View {
        panel
            .frame(maxWidth: .infinity)
            .frame(height: max(0, height - 12))
            .background(Color(uiColor: .systemBackground))
            .overlay(alignment: .top) { dragHandle(height: height) }
            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .shadow(color: .black.opacity(0.13), radius: 12, y: 2)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .allowsHitTesting(isPresented && !returning)
            .accessibilityAction(.escape) { dismissPanel() }
    }

    private func dismissFromHandle() {
        if camera != nil { cancelCamera() } else { dismissPanel() }
    }

    private func dragHandle(height: CGFloat) -> some View {
        Capsule()
            .fill(.regularMaterial)
            .overlay(Capsule().fill(.secondary.opacity(0.45)))
            .frame(width: 56, height: 4)
            .padding(.top, 6)
            .frame(width: 88, height: 44, alignment: .top)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .global)
                    .updating($pull) { value, state, transaction in
                        transaction.animation = nil
                        state = min(height, max(0, value.translation.height))
                    }
                    .onEnded { value in
                        if value.translation.height > height * 0.3 ||
                            value.predictedEndTranslation.height > height * 0.6 {
                            dismissFromHandle()
                        }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(Text("Dismiss panel"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { dismissFromHandle() }
    }
}

extension GeometryProxy {
    var dockDivision: CGRect? {
        #if canImport(UIKit, _version: 9127.0.85)
        if #available(iOS 27.1, *) {
            let bounds = CGRect(origin: .zero, size: size)
            return reservedRegions(kind: .division, options: .includeInactive)
                .first { $0.isActive && bounds.intersects($0.frame) }?.frame
        }
        #endif
        return nil
    }
}
