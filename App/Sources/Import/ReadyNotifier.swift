import UserNotifications

/// Tells the person when a song is ready, if they asked to be told.
struct ReadyNotifier {
    func requestPermission() async {
        // A refusal is the person's answer; the setting simply has no effect.
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert, .sound,
        ])
    }

    func announce(_ song: String) async {
        let content = UNMutableNotificationContent()
        content.title = "Ready to practice"
        content.body = "\(song) is in your library."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil)
        // Not being able to notify does not undo the import; nothing to report.
        try? await UNUserNotificationCenter.current().add(request)
    }
}
