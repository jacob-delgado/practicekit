import Foundation

/// The second sittings waiting, one per person: a long day's first
/// sitting started, its second still to plan. Kept in the app's settings
/// so quitting during the long break between them loses nothing; only
/// the day it is for keeps one.
struct SecondSittings {
    let defaults: UserDefaults

    /// The minutes of the day whose second sitting `person` has waiting
    /// on `day`, if any.
    func dayMinutes(for person: UUID, on day: Date) -> Int? {
        waiting[Self.key(person, day)]
    }

    /// Keeps `person`'s second sitting of a day of `minutes` on `day`;
    /// any waiting from another day goes.
    func keep(_ minutes: Int, for person: UUID, on day: Date) {
        var kept = waiting.filter {
            $0.key.hasSuffix(Self.stamp(day)) && !$0.key.hasPrefix(person.uuidString)
        }
        kept[Self.key(person, day)] = minutes
        defaults.set(kept, forKey: AppSettings.secondSittings)
    }

    /// Forgets `person`'s second sitting: started, or a new length chosen.
    func forget(_ person: UUID) {
        defaults.set(
            waiting.filter { !$0.key.hasPrefix(person.uuidString) },
            forKey: AppSettings.secondSittings)
    }

    private var waiting: [String: Int] {
        defaults.dictionary(forKey: AppSettings.secondSittings) as? [String: Int] ?? [:]
    }

    private static func key(_ person: UUID, _ day: Date) -> String {
        "\(person.uuidString) \(stamp(day))"
    }

    private static func stamp(_ day: Date) -> String {
        String(Int(day.timeIntervalSinceReferenceDate))
    }
}
