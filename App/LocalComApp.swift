import SwiftUI
@main
struct LocalComApp: App {
    @StateObject private var audio = AudioController()
    var body: some Scene {
        WindowGroup {
            ContentView(audio: audio)
                .preferredColorScheme(.dark)
        }
    }
}
