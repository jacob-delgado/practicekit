/// The practice method's two counts that every module reads alike, kept
/// here once (docs/design.md, *The method*): the coach, the journal's
/// reads and their copy can't disagree on what passed or what is full
/// speed, as they could with a copy each.
public enum PracticeMethod {
    /// Clean runs in a row that pass an item, and hold a tempo: one clean
    /// run could be luck.
    public static let cleanInARow = 5

    /// Full speed as a share of a song's full speed: a run at this speed
    /// or faster is at full speed, and one slower never is.
    public static let fullSpeed = 1.0
}
