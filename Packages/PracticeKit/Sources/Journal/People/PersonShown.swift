/// The person a screen shows, as it last read their practice. Work done
/// for someone that Try Again redoes after the screen moved on to someone
/// else still saves for them, but changes the screen only while it shows
/// them, so one person's goals, cards or month never show under another's
/// name.
public struct PersonShown {
    /// The person shown; nil while the screen shows no one.
    public var person: Person?

    /// A screen showing no one yet.
    public init() {}

    /// Whether the screen shows `person` still: never while it shows no
    /// one, so work for someone never lands on a screen left empty.
    public func shows(_ person: Person) -> Bool {
        self.person?.id == person.id
    }
}
