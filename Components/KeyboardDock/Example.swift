import SwiftUI
import KeyboardDock

struct KeyboardDockExample: View {
    struct Pick: Identifiable {
        let id = UUID()
        let image: Image
    }

    @State private var draft = ""
    @State private var menu = false
    @State private var stickers = false
    @FocusState private var typing: Bool
    @State private var picks = KeyboardAttachmentSelection<Pick>()
    @State private var band = ["guitars", "pianokeys", "music.mic"]
        .map { Pick(image: Image(systemName: $0)) }

    var body: some View {
        VStack {
            Spacer()
            KeyboardAttachmentTray(selection: $picks) { pick in
                pick.image.resizable().scaledToFit()
            }
            HStack {
                Button("Add") { menu = true }
                    .keyboardMenu(isPresented: $menu) {
                        KeyboardCameraButton { photo in
                            picks.append(Pick(image: Image(uiImage: photo)))
                            typing = true
                        }
                        .photoSelectionLimit(picks.remainingCapacity)
                        .frame(minHeight: 44)
                        Button("Stickers") {
                            menu = false
                            stickers = true
                        }
                        .frame(minHeight: 44)
                    }
                TextField("Message", text: $draft)
                    .focused($typing)
            }
            .padding()
        }
        .keyboardDock(isPresented: $stickers, focused: $typing) {
            HStack {
                ForEach(band) { instrument in
                    KeyboardAttachmentButton(instrument, selection: $picks) {
                        instrument.image.font(.largeTitle)
                            .frame(width: 80, height: 80)
                    }
                }
            }
        }
    }
}
