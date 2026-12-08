import UserNotifications

/// Tells the person when a song is ready, if they asked to be told.
struct ReadyNotifier {
    /// Asks to notify, the first time; whether notifications are allowed.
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

    /// Whether notifications are refused now: the person can turn them off
    /// in System Settings at any time. Not yet asked isn't refused: the
    /// system is asking while the setting turns on.
    func isRefused() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            == .denied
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
