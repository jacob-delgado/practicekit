import Foundation
import PracticeVocabulary

extension UserDefaults {
    /// Settings for previews, emptied the first time a preview uses them
    /// in a preview host: a preview never shows the pedals assigned in the
    /// Debug app `just run` opens, and what a live preview changes stays
    /// out of that app's settings. A preview that shows settings writes the ones it
    /// shows, since another preview in the same host may have left some.
    @MainActor static let previews: UserDefaults = {
        let name = "PracticeKit.Previews"
        guard let defaults = UserDefaults(suiteName: name) else {
            preconditionFailure(
                "A suite is refused only when named for the app or the global domain; \(name) is neither."
            )
        }
        defaults.removePersistentDomain(forName: name)
        return defaults
    }()
}

extension PedalsModel {
    /// Pedals assigned as `map` says, kept in the previews' settings; the
    /// Settings window's previews show none this way.
    static func preview(_ map: ControllerMap) -> PedalsModel {
        do {
            UserDefaults.previews.set(try JSONEncoder().encode(map), forKey: settingsKey)
        } catch {
            // A map always encodes; were it not to, the preview shows none.
            UserDefaults.previews.removeObject(forKey: settingsKey)
        }
        return PedalsModel(defaults: .previews)
    }
}
