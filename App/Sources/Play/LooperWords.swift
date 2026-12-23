import Accessibility
import AudioEngine

/// What the looper says of itself: its status line, and the changes
/// VoiceOver is told.
extension LooperModel {
    /// What it is doing while on, in its status line: "Recording…".
    var status: String {
        switch phase {
        case .empty: "Ready: Record starts on the next bar."
        case .armed: "Waiting for the next bar…"
        case .recording: "Recording…"
        case .looping: Self.looping(bars: bars, layers: layers)
        }
    }

    /// "Looping 1 bar, 2 layers."
    private static func looping(bars: Int, layers: Int) -> String {
        "Looping \(bars) bar\(bars == 1 ? "" : "s"), \(layers) layer\(layers == 1 ? "" : "s")."
    }

    /// Tells VoiceOver what the status line now shows, as a sighted
    /// person sees it change: timing is the whole point, and the person
    /// is playing, not reading.
    func say(_ news: LooperNews) {
        let words =
            switch news {
            case .recording: "Recording"
            case .looping(let layers): Self.looping(bars: bars, layers: layers)
            }
        AccessibilityNotification.Announcement(words).post()
    }
}
