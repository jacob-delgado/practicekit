extension Rig {
    /// One setting of a rig, which a change writes alone: its name, each
    /// pedal's switch and knobs, the amp's, the cabinet and the guitar's
    /// volume.
    public enum Setting: String, CaseIterable, Sendable {
        /// Its name.
        case name
        /// The gate's switch and threshold.
        case gateIsOn, gateThreshold
        /// The drive's switch and knobs.
        case driveIsOn, drive, driveTone, driveLevel
        /// The amp's knobs.
        case ampGain, ampBass, ampMiddle, ampTreble
        /// The cabinet.
        case cabinet
        /// The echo's switch and knobs.
        case echoIsOn, echoTime, echoFeedback, echoMix
        /// The room's switch and knobs.
        case roomIsOn, roomSize, roomMix
        /// The guitar's level into the rig.
        case guitarVolume
    }

    /// The settings in which this rig and `other` differ.
    public func settings(differingFrom other: Rig) -> Set<Setting> {
        Set(Setting.allCases.filter { !Self.paths[$0, default: .never].same(self, other) })
    }

    /// This rig with `settings` taken from `other`, and every other
    /// setting its own.
    public func taking(_ settings: Set<Setting>, from other: Rig) -> Rig {
        settings.reduce(into: self) { rig, setting in
            Self.paths[setting, default: .never].copy(other, &rig)
        }
    }

    /// Where each setting is in a rig.
    private static let paths: [Setting: SettingPath] = [
        .name: .init(\.name),
        .gateIsOn: .init(\.gate.isOn), .gateThreshold: .init(\.gate.threshold),
        .driveIsOn: .init(\.drive.isOn), .drive: .init(\.drive.drive),
        .driveTone: .init(\.drive.tone), .driveLevel: .init(\.drive.level),
        .ampGain: .init(\.amp.gain), .ampBass: .init(\.amp.bass),
        .ampMiddle: .init(\.amp.middle), .ampTreble: .init(\.amp.treble),
        .cabinet: .init(\.cabinet),
        .echoIsOn: .init(\.echo.isOn), .echoTime: .init(\.echo.time),
        .echoFeedback: .init(\.echo.feedback), .echoMix: .init(\.echo.mix),
        .roomIsOn: .init(\.room.isOn), .roomSize: .init(\.room.size),
        .roomMix: .init(\.room.mix),
        .guitarVolume: .init(\.guitarVolume),
    ]

    /// A setting's place in a rig, read and written through its key path.
    private struct SettingPath: Sendable {
        let same: @Sendable (Rig, Rig) -> Bool
        let copy: @Sendable (Rig, inout Rig) -> Void

        init<Value: Equatable & Sendable>(_ path: WritableKeyPath<Rig, Value> & Sendable) {
            same = { $0[keyPath: path] == $1[keyPath: path] }
            copy = { $1[keyPath: path] = $0[keyPath: path] }
        }

        private init(
            same: @escaping @Sendable (Rig, Rig) -> Bool,
            copy: @escaping @Sendable (Rig, inout Rig) -> Void
        ) {
            self.same = same
            self.copy = copy
        }

        /// No place: what a setting missing from the table would read as,
        /// which the tests rule out.
        static let never = SettingPath(same: { _, _ in true }, copy: { _, _ in })
    }
}

/// A change to one of a person's rigs, waiting to be written: the rig as
/// it is now, and the settings changed, so a write sets those alone and
/// keeps what another window changed meanwhile.
public struct RigEdit: Equatable, Sendable {
    /// The rig with the change.
    public private(set) var rig: Rig
    /// The settings changed since the edit began, set back or not.
    public private(set) var settings: Set<Rig.Setting> = []

    /// An edit of `rig`, nothing changed yet.
    public init(of rig: Rig) {
        self.rig = rig
    }

    /// Records `changed` as the rig now, adding the settings it changed.
    public mutating func record(_ changed: Rig) {
        settings.formUnion(changed.settings(differingFrom: rig))
        rig = changed
    }

    /// `kept` with the settings changed taken from the edit.
    public func applied(to kept: Rig) -> Rig {
        kept.taking(settings, from: rig)
    }
}
