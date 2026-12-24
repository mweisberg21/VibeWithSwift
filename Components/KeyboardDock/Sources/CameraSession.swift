import AVFoundation
import SwiftUI
import Vision

/// Serializes session configuration, lens changes and still capture off the UI thread.
actor CameraSession {
    struct Capabilities: Sendable {
        let canFlip: Bool
        let hasFlash: Bool
    }

    enum Failure: Error {
        case unavailable, denied, capture, noDocument
    }

    nonisolated let feed = CameraFeed()
    private var session: AVCaptureSession { feed.session }
    private let output = AVCapturePhotoOutput()
    private var input: AVCaptureDeviceInput?
    private var delegate: StillCapture?

    func start() async throws -> Capabilities {
        guard let device = camera(.back) ?? camera(.front) ?? AVCaptureDevice.default(for: .video),
              let usage = Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String,
              !usage.isEmpty else { throw Failure.unavailable }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { throw Failure.denied }
        default: throw Failure.denied
        }
        try Task.checkCancellation()
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
        guard session.canAddInput(input) else {
            session.commitConfiguration()
            throw Failure.unavailable
        }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            throw Failure.unavailable
        }
        session.addOutput(output)
        if #available(iOS 16, *), session.isMultitaskingCameraAccessSupported {
            session.isMultitaskingCameraAccessEnabled = true
        }
        session.commitConfiguration()
        self.input = input
        session.startRunning()
        guard session.isRunning else { throw Failure.unavailable }
        return capabilities
    }

    func stop() {
        if session.isRunning { session.stopRunning() }
    }

    private func camera(_ position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    private var otherCamera: AVCaptureDevice? {
        camera(input?.device.position == .back ? .front : .back)
    }

    private var capabilities: Capabilities {
        Capabilities(canFlip: otherCamera != nil, hasFlash: output.supportedFlashModes.contains(.on))
    }

    func flip() throws -> Capabilities {
        guard let previous = input, let device = otherCamera, delegate == nil else { throw Failure.unavailable }
        let next = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        session.removeInput(previous)
        if session.canAddInput(next) {
            session.addInput(next)
            input = next
        } else {
            if session.canAddInput(previous) { session.addInput(previous) }
            session.commitConfiguration()
            throw Failure.unavailable
        }
        session.commitConfiguration()
        return capabilities
    }

    func focus(at point: CGPoint) {
        guard let device = input?.device, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }
        if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
            device.focusPointOfInterest = point
            device.focusMode = .autoFocus
        }
        if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposurePointOfInterest = point
            device.exposureMode = .continuousAutoExposure
        }
    }

    func capture(flash: Bool, orientation: CameraFeed.Orientation) async throws -> UIImage {
        guard session.isRunning, !session.isInterrupted, delegate == nil,
              let connection = output.connection(with: .video), connection.isActive else {
            throw Failure.capture
        }
        if #available(iOS 17, *), let angle = orientation.angle,
           connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        } else if connection.isVideoOrientationSupported,
                  let orientation = AVCaptureVideoOrientation(rawValue: orientation.legacy) {
            connection.videoOrientation = orientation
        }
        let settings = AVCapturePhotoSettings()
        if flash && output.supportedFlashModes.contains(.on) { settings.flashMode = .on }
        defer { delegate = nil }
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            let capture = StillCapture(continuation)
            delegate = capture
            output.capturePhoto(with: settings, delegate: capture)
        }
        try Task.checkCancellation()
        guard let image = UIImage(data: data) else { throw Failure.capture }
        return image
    }

    // Work on one captured frame. Preview frames never need to leave AVFoundation.
    func scan(_ image: UIImage) throws -> UIImage {
        guard let cgImage = image.cgImage else { throw Failure.noDocument }
        let original = CIImage(cgImage: cgImage).oriented(CGImagePropertyOrientation(image.imageOrientation))
        let request = VNDetectRectanglesRequest()
        request.minimumSize = 0.3
        request.minimumAspectRatio = 0.25
        request.minimumConfidence = 0.7
        request.quadratureTolerance = 30
        try VNImageRequestHandler(ciImage: original).perform([request])
        try Task.checkCancellation()
        guard let page = request.results?.first else { throw Failure.noDocument }

        func pixel(_ point: CGPoint) -> CIVector {
            CIVector(x: original.extent.minX + point.x * original.extent.width,
                     y: original.extent.minY + point.y * original.extent.height)
        }

        let corrected = original.applyingFilter("CIPerspectiveCorrection", parameters: [
            "inputTopLeft": pixel(page.topLeft), "inputTopRight": pixel(page.topRight),
            "inputBottomLeft": pixel(page.bottomLeft), "inputBottomRight": pixel(page.bottomRight)
        ])
        guard let result = CIContext().createCGImage(corrected, from: corrected.extent) else {
            throw Failure.noDocument
        }
        return UIImage(cgImage: result)
    }
}

private extension CGImagePropertyOrientation {
    init(_ value: UIImage.Orientation) {
        switch value {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

private final class StillCapture: NSObject, AVCapturePhotoCaptureDelegate {
    private let continuation: CheckedContinuation<Data, Error>
    private var data: Data?

    init(_ continuation: CheckedContinuation<Data, Error>) {
        self.continuation = continuation
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        if error == nil { data = photo.fileDataRepresentation() }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        if let data, error == nil {
            continuation.resume(returning: data)
        } else {
            continuation.resume(throwing: error ?? CameraSession.Failure.capture)
        }
    }
}

// Only CameraSession configures the session. The main actor uses the immutable
// reference to connect a preview layer and observe session notifications.
final class CameraFeed: @unchecked Sendable {
    let session = AVCaptureSession()
    @MainActor weak var view: CameraPreview.Preview?

    nonisolated init() {}

    struct Orientation: Sendable {
        let angle: CGFloat?
        let legacy: Int
    }

    @MainActor var orientation: Orientation {
        Orientation(angle: view?.captureAngle,
                    legacy: view?.preview.connection?.videoOrientation.rawValue ?? AVCaptureVideoOrientation.portrait.rawValue)
    }
}

struct CameraPreview: UIViewRepresentable {
    let feed: CameraFeed
    let aspectChanged: (CGFloat) -> Void
    let focus: (CGPoint, CGPoint) -> Void

    func makeUIView(context: Context) -> Preview {
        let view = Preview()
        view.preview.videoGravity = .resizeAspect
        view.preview.session = feed.session
        feed.view = view
        view.focus = focus
        view.addGestureRecognizer(UITapGestureRecognizer(target: view, action: #selector(Preview.tapped)))
        return view
    }

    func updateUIView(_ view: Preview, context: Context) {
        view.focus = focus
        view.aspectChanged = aspectChanged
        view.setNeedsLayout()
    }

    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var focus: ((CGPoint, CGPoint) -> Void)?
        var aspectChanged: ((CGFloat) -> Void)?
        private var reportedAspect: CGFloat?
        private var coordinator: AnyObject?
        private var observation: NSKeyValueObservation?

        var captureAngle: CGFloat? {
            if #available(iOS 17, *), let rotation = coordinator as? AVCaptureDevice.RotationCoordinator {
                return rotation.videoRotationAngleForHorizonLevelCapture
            }
            return nil
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            defer { updateAspect() }
            if #available(iOS 17, *),
               let device = (preview.connection?.inputPorts.first?.input as? AVCaptureDeviceInput)?.device {
                // A new lens has its own sensor orientation. The preview follows
                // its layer, while a photo follows the physical capture angle.
                if (coordinator as? AVCaptureDevice.RotationCoordinator)?.device !== device {
                    let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: preview)
                    coordinator = rotation
                    observation = rotation.observe(\.videoRotationAngleForHorizonLevelPreview) { [weak self] _, _ in
                        Task { @MainActor in self?.setNeedsLayout() }
                    }
                }
                if let connection = preview.connection,
                   let rotation = coordinator as? AVCaptureDevice.RotationCoordinator {
                    let angle = rotation.videoRotationAngleForHorizonLevelPreview
                    if connection.isVideoRotationAngleSupported(angle), connection.videoRotationAngle != angle {
                        connection.videoRotationAngle = angle
                    }
                }
                return
            }
            guard let scene = window?.windowScene,
                  let orientation = AVCaptureVideoOrientation(rawValue: scene.interfaceOrientation.rawValue),
                  let connection = preview.connection, connection.isVideoOrientationSupported,
                  connection.videoOrientation != orientation else { return }
            connection.videoOrientation = orientation
        }

        // The preview layer accounts for the camera format and its applied
        // rotation, which can differ from the shape of a split-screen pane.
        private var picture: CGRect {
            preview.layerRectConverted(fromMetadataOutputRect: CGRect(x: 0, y: 0, width: 1, height: 1))
        }

        private func updateAspect() {
            guard preview.connection?.isActive == true else { return }
            let frame = picture
            guard frame.width > 0, frame.height > 0 else { return }
            let aspect = frame.width / frame.height
            guard aspect.isFinite, abs(aspect - (reportedAspect ?? 0)) > 0.001 else { return }
            reportedAspect = aspect
            Task { @MainActor [weak self] in
                guard self?.reportedAspect == aspect else { return }
                self?.aspectChanged?(aspect)
            }
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            let point = gesture.location(in: self)
            guard picture.contains(point) else { return }
            focus?(point, preview.captureDevicePointConverted(fromLayerPoint: point))
        }
    }
}
