/// Which journal a model of the person practicing's settings reads from
/// and keeps in, and whose they are: the preferences'
/// (``PreferencesModel``) and the app's pedals'. A journal is bound as it
/// opens and let go as it closes; the switch of who's practicing builds
/// it for someone, or for no one.
public enum SettingsBinding<Problems> {
    /// No journal open: nothing is read, and nothing can change.
    case unbound
    /// A journal open, its failures said in `Problems`, and no one chosen:
    /// nothing to read, and nothing can change.
    case bound(Journal, Problems)
    /// A journal open, and someone practicing: theirs are read, and can
    /// change.
    case practicing(Person, Journal, Problems)

    /// The binding once the switch builds toward `person`, or toward no
    /// one: unbound still while no journal is open.
    public func building(toward person: Person?) -> Self {
        switch self {
        case .unbound:
            .unbound
        case .bound(let journal, let problems), .practicing(_, let journal, let problems):
            if let person {
                .practicing(person, journal, problems)
            } else {
                .bound(journal, problems)
            }
        }
    }

    /// Whether a change can be kept: someone practices in an open
    /// journal.
    public var canChange: Bool {
        if case .practicing = self { true } else { false }
    }
}
