import AVFoundation
import SwiftUI

struct CameraCard<Handle: View>: View {
    let request: CameraRequest
    let back: () -> Void
    let choosePhoto: () -> Void
    let captured: (UIImage) -> Void
    let handle: (CGFloat) -> Handle

    @Environment(\.accessibilityReduceMotion) private var reduced
    private var camera: CameraSession { request.camera }
    @State private var capabilities: CameraSession.Capabilities?
    @State private var sessionFailure: CameraSession.Failure?
    @State private var captureError: String?
    @State private var interrupted = false
    @State private var options = false
    @State private var discovered = false
    @State private var flash = false
    @State private var scan = false
    @State private var command: Command?
    @State private var focusPoint: CGPoint?
    @State private var revealing = true
    @State private var liveAspect: CGFloat?
    #if targetEnvironment(simulator)
    @State private var sampleIndex = 0
    private var sample: UIImage? {
        if scan && sampleIndex == 0, let document = request.document { return document }
        guard request.samples.indices.contains(sampleIndex) else { return nil }
        return request.samples[sampleIndex]
    }
    #endif

    private enum Command { case capture, flip }

    private var motion: Animation? {
        reduced ? nil : .spring(response: 0.33, dampingFraction: 0.87)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = cardSize(in: proxy.size)
            let shape = RoundedRectangle(cornerRadius: min(52, min(size.width, size.height) / 6),
                                         style: .continuous)
            card(in: size)
                .environment(\.colorScheme, .dark)
                .frame(width: size.width, height: size.height)
                .clipShape(shape)
                .contentShape(shape)
                .shadow(color: .black.opacity(0.16), radius: 16, y: 4)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityIdentifier("KeyboardDock.Camera")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .background(alignment: .bottom) {
                    if size.width < proxy.size.width {
                        // Soften the ends of the covered composer in wide panes.
                        Rectangle()
                            .fill(.background)
                            .frame(height: min(160, size.height))
                            .mask(LinearGradient(colors: [.clear, .black, .black],
                                                 startPoint: .top, endPoint: .bottom))
                            .padding(.horizontal, -12)
                            .padding(.bottom, -12)
                            .allowsHitTesting(false)
                    }
                }
        }
        .padding(12)
        .foregroundStyle(.white)
        .buttonStyle(.plain)
        .task { await start() }
        .task(id: command) { await performCommand() }
        .task(id: focusPoint) {
            guard focusPoint != nil else { return }
            do { try await Task.sleep(nanoseconds: 900_000_000) } catch { return }
            withAnimation(reduced ? nil : .easeOut(duration: 0.18)) { focusPoint = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.wasInterruptedNotification,
                                                        object: camera.feed.session)) { _ in interrupted = true }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.interruptionEndedNotification,
                                                        object: camera.feed.session)) { _ in interrupted = false }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification,
                                                        object: camera.feed.session)
            .receive(on: DispatchQueue.main)) { _ in
            stopCamera()
        }
        .onDisappear { Task { await camera.stop() } }
    }

    private func cardSize(in space: CGSize) -> CGSize {
        // Start at the normal photo ratio until the preview reports the
        // active lens and rotation. Keep room for three controls in short panes.
        var aspect = liveAspect ?? (space.width > space.height ? 4.0 / 3 : 3.0 / 4)
        #if targetEnvironment(simulator)
        if let sample, sample.size.width > 0, sample.size.height > 0 {
            aspect = sample.size.width / sample.size.height
        }
        #endif
        let width = min(space.width, 640, max(224, space.height * aspect))
        return CGSize(width: width, height: min(space.height, max(168, width / aspect)))
    }

    private func card(in size: CGSize) -> some View {
        let compact = size.height < 224 || size.width < 276
        let sideShutter = scan && size.width > size.height
        let scanInset: CGFloat = sideShutter ? min(compact ? 72 : 82, max(0, (size.width - 128) / 2)) : 0
        let verticalInset: CGFloat = sideShutter && !compact ? 12 : 0
        return ZStack {
            Color(white: 0.12)
            if sessionFailure != nil {
                fallback
            } else {
                viewfinder
                    .overlay { if scan && !compact { scanGuide } }
                    .padding(.horizontal, scanInset)
                    .padding(.vertical, verticalInset)
                    .opacity(revealing || command == .flip || interrupted ? 0 : 1)
                    .animation(reduced ? nil : .easeOut(duration: 0.24), value: revealing)
                    .animation(reduced ? nil : .easeOut(duration: 0.18), value: command == .flip)
                    .accessibilityHidden(true)
                if let focusPoint {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(.yellow, lineWidth: 1.3)
                        .frame(width: 60, height: 60)
                        .position(x: focusPoint.x + scanInset, y: focusPoint.y + verticalInset)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                if interrupted {
                    VStack {
                        Text("Camera paused")
                        Button("Choose Photo", action: choosePhoto)
                            .padding(.horizontal, 16).frame(minHeight: 44).cameraGlass()
                    }
                }
                #if targetEnvironment(simulator)
                if sample != nil && !(compact && options) {
                    Text("Simulator")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.56), in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(18)
                        .allowsHitTesting(false)
                }
                #endif
                if command == .capture {
                    Color.white.opacity(reduced ? 0 : flash ? 0.85 : 0.25)
                    ProgressView().tint(.white)
                }
                if let message = captureError {
                    Text(message)
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)
                        .padding(10)
                        .background(.black.opacity(0.75), in: Capsule())
                        .allowsHitTesting(false)
                        .task(id: message) {
                            UIAccessibility.post(notification: .announcement, argument: message)
                            do { try await Task.sleep(nanoseconds: 2_000_000_000) } catch { return }
                            captureError = nil
                        }
                }
            }
            // The handle's 44-point drag target can extend behind the compact tools.
            handle(size.height).frame(maxHeight: .infinity, alignment: .top)
            controls(in: size, compact: compact, sideShutter: sideShutter)
        }
    }

    private func stopCamera(_ failure: CameraSession.Failure = .unavailable) {
        sessionFailure = failure
        capabilities = nil
        command = nil
        Task { await camera.stop() }
    }

    @ViewBuilder private var viewfinder: some View {
        #if targetEnvironment(simulator)
        if let sample {
            Color.clear.overlay {
                Image(uiImage: sample)
                    .resizable().scaledToFit()
                    .id(sampleIndex)
            }
            .clipped()
            .allowsHitTesting(false)
        }
        #else
        CameraPreview(feed: camera.feed, aspectChanged: { liveAspect = $0 }) { location, point in
            guard capabilities != nil, command == nil else { return }
            focusPoint = location
            Task { await camera.focus(at: point) }
        }
        #endif
    }

    private var scanGuide: some View {
        RoundedRectangle(cornerRadius: 18)
            .stroke(.yellow.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
            .padding(5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var fallback: some View {
        VStack(spacing: 10) {
            Text(sessionFailure == .denied ? "Camera access is off" : "Camera unavailable")
                .font(.headline)
            Button("Choose Photo", action: choosePhoto)
                .font(.body.weight(.medium))
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .cameraGlass()
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
        .padding(.bottom, 50)
    }

    private func controls(in size: CGSize, compact: Bool, sideShutter: Bool) -> some View {
        let inset: CGFloat = compact ? 12 : size.height < 276 || scan ? 16 : 24
        let spacing: CGFloat = compact ? 4 : min(16, (size.height - 2 * inset - 4 * 44) / 3)
        return ZStack(alignment: .bottom) {
            HStack(alignment: .bottom) {
                Button(action: back) {
                    Image(systemName: "chevron.left").cameraControl()
                }
                .accessibilityLabel("Back to attachments")
                Spacer()
                if let capabilities {
                    VStack(alignment: .trailing, spacing: spacing) {
                        if options && !compact {
                            tools(capabilities, compact: false)
                                .transition(toolTransition)
                        }
                        Button {
                            discovered = true
                            options.toggle()
                        } label: {
                            Image(systemName: options ? "xmark" : "ellipsis")
                                .cameraControl()
                                .overlay(alignment: .topTrailing) {
                                    if !discovered {
                                        Circle().fill(.blue)
                                            .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 0.7))
                                            .frame(width: 10, height: 10)
                                            .padding(2)
                                    }
                                }
                        }
                        .accessibilityLabel(options ? "Hide camera controls" : "Camera controls")
                    }
                    .disabled(command != nil || interrupted)
                }
            }
            if !sideShutter && sessionFailure == nil {
                shutter.offset(y: 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .overlay(alignment: .leading) {
            if sideShutter && capabilities != nil {
                // Leave 8 pt between the 64 pt shutter and the 44 pt Back button.
                shutter.offset(x: -8, y: min(0, (size.height - 192) / 2))
            }
        }
        .overlay(alignment: .topTrailing) {
            if compact, options, let capabilities {
                HStack(spacing: spacing) { tools(capabilities, compact: true) }
                    .disabled(command != nil || interrupted)
                    .transition(toolTransition)
            }
        }
        .padding(inset)
        .animation(motion, value: options)
    }

    private var toolTransition: AnyTransition {
        reduced ? .opacity : .offset(y: 32).combined(with: .opacity).combined(with: .scale(scale: 0.64, anchor: .bottomTrailing))
    }

    @ViewBuilder private func tools(_ capabilities: CameraSession.Capabilities, compact: Bool) -> some View {
        Button {
            scan.toggle()
            captureError = nil
            options = false
        } label: {
            ScanLabel(selected: scan, compact: compact)
        }
        .accessibilityLabel("Scan")
        .accessibilityValue(scan ? "On" : "Off")
        .transition(toolTransition)

        if capabilities.hasFlash {
            Button { flash.toggle() } label: {
                Image(systemName: flash ? "bolt.fill" : "bolt.slash.fill")
                    .foregroundStyle(flash ? .yellow : .white)
                    .cameraControl()
            }
            .accessibilityLabel("Flash")
            .accessibilityValue(flash ? "On" : "Off")
            .transition(toolTransition)
        }

        if capabilities.canFlip {
            Button { command = .flip } label: {
                Image(systemName: "arrow.triangle.2.circlepath").cameraControl()
            }
            .accessibilityLabel("Flip camera")
            .transition(toolTransition)
        }
    }

    private var shutter: some View {
        Button {
            options = false
            command = .capture
        } label: {
            Circle()
                .fill(scan ? .yellow : .white.opacity(0.94))
                .frame(width: 52, height: 52)
                .scaleEffect(command == .capture && !reduced ? 0.84 : 1)
                .frame(width: 64, height: 64)
                .background(Circle().fill(.black.opacity(0.3)))
                .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1.4))
        }
        .accessibilityLabel(scan ? "Scan document" : "Take photo")
        .disabled(capabilities == nil || command != nil || interrupted)
    }

    private func start() async {
        do {
            #if targetEnvironment(simulator)
            guard !request.samples.isEmpty else { throw CameraSession.Failure.unavailable }
            let available = CameraSession.Capabilities(canFlip: request.samples.count > 1, hasFlash: true)
            #else
            let available = try await camera.start()
            #endif
            guard !Task.isCancelled, sessionFailure == nil else { return }
            capabilities = available
            if !reduced { try await Task.sleep(nanoseconds: 120_000_000) }
            revealing = false
        } catch {
            guard !Task.isCancelled, sessionFailure == nil else { return }
            stopCamera(error as? CameraSession.Failure ?? .unavailable)
        }
    }

    private func performCommand() async {
        guard let action = command, sessionFailure == nil else { return }
        captureError = nil
        defer { command = nil }
        do {
            switch action {
            case .flip:
                #if targetEnvironment(simulator)
                sampleIndex = (sampleIndex + 1) % request.samples.count
                #else
                let available = try await camera.flip()
                guard !Task.isCancelled, sessionFailure == nil else { return }
                capabilities = available
                #endif
                flash = false
                focusPoint = nil
            case .capture:
                #if targetEnvironment(simulator)
                guard let photo = sample else { throw CameraSession.Failure.capture }
                #else
                let photo = try await camera.capture(flash: flash, orientation: camera.feed.orientation)
                #endif
                let result: UIImage
                if scan {
                    do { result = try await camera.scan(photo) }
                    catch { throw CameraSession.Failure.noDocument }
                } else {
                    result = photo
                }
                guard !Task.isCancelled, sessionFailure == nil else { return }
                captured(result)
            }
        } catch {
            guard !Task.isCancelled, sessionFailure == nil else { return }
            if case .flip = action {
                stopCamera()
            } else {
                captureError = error as? CameraSession.Failure == .noDocument
                    ? String(localized: "No document detected")
                    : String(localized: "Couldn’t take photo")
            }
        }
    }
}

private struct ScanLabel: View {
    let selected: Bool
    let compact: Bool
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(spacing: 0) {
            if expanded && !compact {
                Text("Scan")
                    .font(.caption.weight(.medium))
                    .padding(.leading, 14)
            }
            Image(systemName: "doc.viewfinder")
                .font(.system(size: 18, weight: .medium))
                .frame(width: 44, height: 44)
        }
        .foregroundStyle(selected ? .yellow : .white)
        .cameraGlass()
        .task {
            if !reduced {
                do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
            }
            withAnimation(reduced ? nil : .spring(response: 0.28, dampingFraction: 0.88)) { expanded = true }
        }
    }
}

private extension View {
    func cameraControl() -> some View {
        font(.system(size: 17, weight: .semibold))
            .frame(width: 44, height: 44)
            .cameraGlass()
    }

    func cameraGlass() -> some View {
        modifier(CameraGlass())
    }
}

private struct CameraGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26, *), !opaque {
            content.glassEffect(.regular.tint(.black.opacity(0.34)).interactive(), in: .capsule)
        } else {
            content
                .background(.black.opacity(opaque ? 1 : 0.62), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.7))
        }
    }
}
