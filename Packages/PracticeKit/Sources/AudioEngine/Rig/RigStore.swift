import Foundation

/// Where each person's four rigs are kept: the app's settings, one entry per
/// person. A backup carries them as JSON text, and a restore adds only the
/// people this Mac has no rigs for, since rigs already here are newer.
public struct RigStore: @unchecked Sendable {
    // UserDefaults is documented as thread-safe; it is not marked Sendable.
    private let defaults: UserDefaults
    private static let prefix = "rigs-"

    /// A store in `defaults`.
    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// `person`'s rigs, or the starters if they have none saved, or what is
    /// saved can't be read or isn't exactly four (slots A to D).
    public func rigs(for person: UUID?) -> [Rig] {
        defaults.data(forKey: Self.key(person)).flatMap(Self.decode) ?? Rig.starters
    }

    /// Saves `rigs` as `person`'s.
    public func save(_ rigs: [Rig], for person: UUID?) {
        defaults.set(try? JSONEncoder().encode(rigs), forKey: Self.key(person))
    }

    /// Every person's saved rigs, by key, as JSON text: for a backup.
    public func saved() -> [String: String] {
        defaults.dictionaryRepresentation().reduce(into: [:]) { rigs, entry in
            guard entry.key.hasPrefix(Self.prefix), let data = entry.value as? Data,
                let text = String(data: data, encoding: .utf8)
            else { return }
            rigs[entry.key] = text
        }
    }

    /// Adds the rigs in `backup` for people with none here, skipping
    /// anything that isn't rigs. Returns how many people's rigs were added.
    public func restore(_ backup: [String: String]) -> Int {
        var added = 0
        for (key, text) in backup
        where key.hasPrefix(Self.prefix) && defaults.data(forKey: key) == nil {
            // A backup is a file from anywhere: only a full set of rigs is
            // taken, so slots A to D always exist.
            guard let data = text.data(using: .utf8), Self.decode(data) != nil else { continue }
            defaults.set(data, forKey: key)
            added += 1
        }
        return added
    }

    /// The rigs in `data`, if it holds exactly one for each slot.
    private static func decode(_ data: Data) -> [Rig]? {
        guard let rigs = try? JSONDecoder().decode([Rig].self, from: data),
            rigs.count == Rig.starters.count
        else { return nil }
        return rigs
    }

    private static func key(_ person: UUID?) -> String {
        prefix + (person?.uuidString ?? "anyone")
    }
}
