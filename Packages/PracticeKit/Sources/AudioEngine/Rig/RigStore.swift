import Foundation
import PracticeVocabulary

/// Where each person's four rigs are kept: the app's settings, one entry per
/// person.
public struct RigStore: @unchecked Sendable {
    // UserDefaults is documented as thread-safe; it is not marked Sendable.
    private let defaults: UserDefaults
    private static let prefix = "rigs-"

    /// A store in `defaults`, which the app chooses: its own settings, or
    /// a UI test's or a preview's.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// `person`'s rigs, or the starters if they have none saved, or what is
    /// saved can't be read or isn't exactly four (slots A to D).
    public func rigs(for person: UUID?) -> [Rig] {
        defaults.data(forKey: Self.key(person)).flatMap(Self.decode) ?? Rig.starters
    }

    /// Saves `rigs` as `person`'s. Rigs that can't be saved (a knob set to
    /// no number) leave the ones saved before as they were.
    public func save(_ rigs: [Rig], for person: UUID?) throws {
        defaults.set(try JSONEncoder().encode(rigs), forKey: Self.key(person))
    }

    /// Forgets `person`'s rigs: they were removed.
    public func forget(_ person: UUID) {
        defaults.removeObject(forKey: Self.key(person))
    }

    /// The rigs in `data`, if it holds exactly one for each slot.
    private static func decode(_ data: Data) -> [Rig]? {
        let rigs: [Rig]
        do {
            rigs = try JSONDecoder().decode([Rig].self, from: data)
        } catch {
            // Rigs this version can't read (edited by hand, or saved by a
            // newer PracticeKit) give way to the starters: a rig is a few
            // knobs, set again in a minute.
            return nil
        }
        return rigs.count == Rig.starters.count ? rigs : nil
    }

    private static func key(_ person: UUID?) -> String {
        prefix + (person?.uuidString ?? "anyone")
    }
}
