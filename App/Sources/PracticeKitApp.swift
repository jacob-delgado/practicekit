import SwiftUI

@main
struct PracticeKitApp: App {
    var body: some Scene {
        WindowGroup {
            MainWindow()
        }
        .commands {
            PlaybackCommands()
        }
    }
}
