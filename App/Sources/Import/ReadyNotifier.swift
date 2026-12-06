import UserNotifications

/// Tells the person when a song is ready, if they asked to be told.
struct ReadyNotifier {
    func requestPermission() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [
                .alert, .sound,
            ])
        } catch {
            // A refusal is the person's answer; the setting simply has no
            // effect.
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
