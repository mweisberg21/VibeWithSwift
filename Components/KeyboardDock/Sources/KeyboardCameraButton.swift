import PhotosUI
import SwiftUI

/// An attachment action that replaces the software keyboard with the camera.
///
/// Place this inside `keyboardMenu(isPresented:content:)` on a screen with a
/// keyboard dock. Without a dock, the camera appears in a system sheet. Add
/// `NSCameraUsageDescription` to the app's Info.plist. The menu closes and
/// delivers a still image on the main actor. Nothing is written to Photos.
/// If the camera is unavailable, the user can choose a photo instead.
public struct KeyboardCameraButton<Label: View>: View {
    @Environment(\.presentKeyboardCamera) private var present
    private let onCapture: @MainActor (UIImage) -> Void
    private let label: Label
    private var selectionLimit: Int? = 1

    /// Creates a camera action with a custom menu row.
    public init(onCapture: @escaping @MainActor (UIImage) -> Void, @ViewBuilder label: () -> Label) {
        self.onCapture = onCapture
        self.label = label()
    }

    /// Creates a camera action with a standard Camera label.
    public init(onCapture: @escaping @MainActor (UIImage) -> Void) where Label == SwiftUI.Label<Text, Image> {
        self.init(onCapture: onCapture) { SwiftUI.Label("Camera", systemImage: "camera") }
    }

    /// Sets the number of photos the fallback picker can return. The default is one.
    /// Pass nil for unlimited selection or zero to disable this action. A camera
    /// capture still returns one image. Multiple picks arrive in selection order.
    public func photoSelectionLimit(_ limit: Int?) -> Self {
        var copy = self
        copy.selectionLimit = limit.map { max(0, $0) }
        return copy
    }

    public var body: some View {
        Button {
            #if targetEnvironment(simulator)
            let request = CameraRequest(onCapture: onCapture, selectionLimit: selectionLimit,
                                        samples: samples, document: document)
            #else
            let request = CameraRequest(onCapture: onCapture, selectionLimit: selectionLimit)
            #endif
            present?(request)
        } label: {
            label
        }
        .disabled(present == nil || selectionLimit == 0)
        .opacity(selectionLimit == 0 ? 0.45 : 1)
    }

    #if targetEnvironment(simulator)
    private var samples: [UIImage] = []
    private var document: UIImage?

    /// Supplies optional, visibly marked stills for exercising capture in Simulator.
    /// Without samples the normal no-camera fallback is used.
    public func simulatorPreview(back: UIImage, front: UIImage? = nil, document: UIImage? = nil) -> Self {
        var copy = self
        copy.samples = [back, front].compactMap { $0 }
        copy.document = document
        return copy
    }
    #endif
}

struct CameraRequest: Identifiable {
    let id = UUID()
    let camera = CameraSession()
    var back: @MainActor () -> Void = {}
    var choosePhoto: @MainActor () -> Void = {}
    let onCapture: @MainActor (UIImage) -> Void
    let selectionLimit: Int?
    #if targetEnvironment(simulator)
    var samples: [UIImage] = []
    var document: UIImage?
    #endif
}

private enum CameraActionKey: EnvironmentKey {
    static let defaultValue: (@MainActor (CameraRequest) -> Void)? = nil
}

extension EnvironmentValues {
    var presentKeyboardCamera: (@MainActor (CameraRequest) -> Void)? {
        get { self[CameraActionKey.self] }
        set { self[CameraActionKey.self] = newValue }
    }
}

// The picker is presented from the app hierarchy, never from the input window.
struct CameraPhotoPicker: View {
    let request: CameraRequest
    @Binding var presented: CameraRequest?
    @State private var load: PhotoLoad?
    @State private var failed = false

    var body: some View {
        SystemPhotoPicker(limit: request.selectionLimit, select: select)
            .disabled(load != nil)
            .accessibilityHidden(load != nil)
            .overlay {
                if load != nil {
                    VStack(spacing: 16) {
                        ProgressView()
                        Button("Cancel", role: .cancel) {
                            cancelLoad()
                            presented = nil
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.regularMaterial)
                }
            }
            .alert("Couldn’t Load Photo", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
            .onDisappear(perform: cancelLoad)
    }

    @MainActor private final class PhotoLoad {
        let providers: [NSItemProvider]
        var images: [UIImage] = []
        var progress: Progress?

        init(_ providers: [NSItemProvider]) {
            self.providers = providers
        }
    }

    private func select(_ providers: [NSItemProvider]) {
        guard presented?.id == request.id, load == nil else { return }
        guard !providers.isEmpty else {
            presented = nil
            return
        }
        let batch = PhotoLoad(providers)
        load = batch
        loadNext(batch)
    }

    // Decode one image at a time. Deliver only complete batches so that cancelling
    // a slow download or retrying a failed item never partially edits the draft.
    private func loadNext(_ batch: PhotoLoad) {
        let provider = batch.providers[batch.images.count]
        batch.progress = provider.loadObject(ofClass: UIImage.self) { [weak batch] object, _ in
            let image = object as? UIImage
            Task { @MainActor in
                guard let batch, load === batch, presented?.id == request.id else { return }
                guard let image else {
                    load = nil
                    failed = true
                    return
                }
                batch.images.append(image)
                if batch.images.count < batch.providers.count {
                    loadNext(batch)
                    return
                }
                load = nil
                presented = nil
                for photo in batch.images { request.onCapture(photo) }
            }
        }
    }

    private func cancelLoad() {
        load?.progress?.cancel()
        load = nil
    }
}

private struct SystemPhotoPicker: UIViewControllerRepresentable {
    let limit: Int?
    let select: @MainActor ([NSItemProvider]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(select: select)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = limit ?? 0
        if limit != 1 { configuration.selection = .ordered }
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: PHPickerViewController, context: Context) {}

    @MainActor final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let select: @MainActor ([NSItemProvider]) -> Void

        init(select: @escaping @MainActor ([NSItemProvider]) -> Void) {
            self.select = select
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            select(results.map(\.itemProvider))
        }
    }
}
