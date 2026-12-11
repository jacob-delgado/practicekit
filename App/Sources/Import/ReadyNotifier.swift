import UserNotifications

/// Tells the person when a song is ready, if they asked to be told: the
/// system's notifications in the app, a stand-in in a preview, so a
/// preview never asks the system for permission.
protocol ReadyNotifying: Sendable {
    /// Asks to notify, the first time; whether notifications are allowed,
    /// then or as System Settings now says.
    func requestPermission() async -> Bool
    /// Says `song` is in the library.
    func announce(_ song: String) async
}

/// Notifies through the system's notification center.
struct ReadyNotifier: ReadyNotifying {
    func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [
                .alert, .sound,
            ])
        } catch {
            // The system couldn't ask: as good as a refusal, which the
            // import screen says, with where to allow them.
            return false
        }
    }

    func announce(_ song: String) async {
        let content = UNMutableNotificationContent()
        content.title = "Ready to practice"
        content.body = "\(song) is in your library."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            // Not being able to notify does not undo the import, which the
            // import list already shows done; nothing more to report.
        }
    }
}

/// Notifications in a preview: allowed or not as the preview says, and
/// never shown.
struct PreviewNotifier: ReadyNotifying {
    let isAllowed: Bool

    func requestPermission() async -> Bool { isAllowed }

    func announce(_ song: String) async {}
}
