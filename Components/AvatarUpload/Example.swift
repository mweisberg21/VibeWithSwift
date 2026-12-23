import SwiftUI
import AvatarUpload

struct AvatarUploadExample: View {
    @State private var saved = "sun.max.fill"
    @State private var pending: String?
    @State private var progress: Double?

    var body: some View {
        VStack {
            AvatarUpload(id: pending ?? saved, progress: progress) {
                Image(systemName: pending ?? saved)
                    .resizable().scaledToFit()
            }
            .frame(width: 112, height: 112)
            Button(pending == nil ? "Change photo" : "Cancel upload") {
                if pending == nil {
                    pending = saved == "sun.max.fill" ? "moon.fill" : "sun.max.fill"
                    progress = 0
                } else {
                    pending = nil
                    progress = nil
                }
            }
        }
        .task(id: pending) {
            guard let pending else { return }
            // Simulate the transfer and keep the original until it succeeds.
            for step in 1...30 {
                do { try await Task.sleep(nanoseconds: 100_000_000) }
                catch { return }
                progress = Double(step) / 30
            }
            saved = pending
            self.pending = nil
            progress = nil
        }
    }
}
