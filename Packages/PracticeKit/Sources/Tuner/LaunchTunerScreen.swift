/// Whether a window shows the tuner the app opens on (docs/design.md,
/// *Opening the app*), and how it was left. Only the first window of a
/// launch opens on it, unless Settings turned it off. While it shows it
/// fills the window's detail, and the sidebar shows nothing chosen.
public enum LaunchTunerScreen: Equatable, Sendable {
    /// Never shown in this window.
    case notShown
    /// Filling the window: tune, then on to Play.
    case showing
    /// "I'll Use My Own Tuner" was pressed: it says where to turn it back
    /// on, then goes on to Play.
    case sayingWhereToTurnItBackOn
    /// Left, and how.
    case left(Leaving)

    /// How the tuner was left.
    public enum Leaving: Equatable, Sendable {
        /// On to Play: playing through the rig after "I'm in Tune, Start
        /// Playing", the guitar tuned; with the rig off after Skip or the
        /// person's own tuner.
        case toPlay(startsPlaying: Bool)
        /// For a screen the person chose (the sidebar, a drop, a menu,
        /// Start a Session…): the guitar counts as tuned if the last string
        /// heard was.
        case forAScreen
    }

    /// Why a button's press changed nothing: it isn't on the tuner as it
    /// shows now.
    public enum Refusal: Error, Equatable {
        /// Pressed with the tuner not showing.
        case notShowing
        /// Answered with no word of where to turn it back on showing.
        case notSayingWhereToTurnItBackOn
    }

    /// The tuner as a window opens: shown when it is the launch's first
    /// window and the person `opensOnTuner`.
    public init(firstWindowThisLaunch: Bool, opensOnTuner: Bool) {
        self = firstWindowThisLaunch && opensOnTuner ? .showing : .notShown
    }

    /// Whether it fills the window, its words on the person's own tuner
    /// included.
    public var isShown: Bool {
        switch self {
        case .showing, .sayingWhereToTurnItBackOn: true
        case .notShown, .left: false
        }
    }

    /// "I'm in Tune, Start Playing" (Return).
    public func inTune() throws(Refusal) -> Self {
        guard self == .showing else { throw .notShowing }
        return .left(.toPlay(startsPlaying: true))
    }

    /// Skip (Escape).
    public func skipped() throws(Refusal) -> Self {
        guard self == .showing else { throw .notShowing }
        return .left(.toPlay(startsPlaying: false))
    }

    /// "I'll Use My Own Tuner": it says where to turn it back on first.
    public func usingOwnTuner() throws(Refusal) -> Self {
        guard self == .showing else { throw .notShowing }
        return .sayingWhereToTurnItBackOn
    }

    /// The words on where to turn it back on were read: on to Play.
    public func toldWhereToTurnItBackOn() throws(Refusal) -> Self {
        guard self == .sayingWhereToTurnItBackOn else { throw .notSayingWhereToTurnItBackOn }
        return .left(.toPlay(startsPlaying: false))
    }

    /// A screen was chosen, which the tuner gives way to if it shows. A
    /// screen chosen with no tuner showing leaves things as they are.
    public func screenChosen() -> Self {
        isShown ? .left(.forAScreen) : self
    }
}
