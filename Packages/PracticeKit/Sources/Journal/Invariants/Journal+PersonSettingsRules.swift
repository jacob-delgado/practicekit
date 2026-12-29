import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// The rules a person's settings keep: their rigs, their pedals, their
    /// preferences and the sound devices they chose, and the second
    /// sitting waiting for them.
    static var personSettingsRules: [InvariantRule] {
        [
            .face("secondSitting", of: Person.self, secondSittingBroken),
            .key(PersonPreferences.self, "(person)") { [$0.person.persistentModelID] },
            .face("guitarInput", of: PersonPreferences.self, guitarInputBroken),
            .key(SoundDeviceRecord.self, "(uid)") { [$0.uid] },
            chosenSoundDeviceRule,
            .key(SavedRig.self, "(person, slotValue)") {
                [$0.person.persistentModelID, $0.slotValue]
            },
            allFourRigsRule,
            .key(PedalAssignment.self, "(person, actionValue)") {
                [$0.person.persistentModelID, $0.actionValue]
            },
            pedalTriggerKey,
            .face("trigger", of: PedalAssignment.self, pedalTriggerBroken),
        ]
    }

    /// A second sitting waiting has its day and its day's minutes, more
    /// than none; none waiting has neither.
    private static var secondSittingBroken: [Predicate<Person>] {
        [
            #Predicate { $0.secondSittingDayValue != nil && $0.secondSittingMinutes == nil },
            #Predicate { $0.secondSittingDayValue == nil && $0.secondSittingMinutes != nil },
            #Predicate { ($0.secondSittingMinutes ?? 1) < 1 },
        ]
    }

    /// One input has its index, 0 or more; the pair has none.
    private static var guitarInputBroken: [Predicate<PersonPreferences>] {
        let single = PersonPreferences.GuitarInputKind.single.rawValue
        let pair = PersonPreferences.GuitarInputKind.stereoPair.rawValue
        return [
            #Predicate { $0.guitarInputKindValue == single && $0.guitarInputIndex == nil },
            #Predicate { $0.guitarInputKindValue == pair && $0.guitarInputIndex != nil },
            #Predicate { ($0.guitarInputIndex ?? 0) < 0 },
        ]
    }

    /// Every sound device kept is one someone chose: one no choice names
    /// is deleted as the choice goes, so a person removed leaves no device
    /// of theirs named behind.
    private static var chosenSoundDeviceRule: InvariantRule {
        InvariantRule(name: "chosen SoundDeviceRecord") { context in
            try context.fetchIdentifiers(FetchDescriptor<SoundDeviceRecord>())
                .count { try choicesNaming([$0], in: context) == 0 }
        }
    }

    /// A person's rigs are none, or one in each of A to D: the first
    /// change keeps all four. Checked against A to D written out, not
    /// `RigSlot.allCases`, so a slot added must change this rule too.
    private static var allFourRigsRule: InvariantRule {
        InvariantRule(name: "rigs SavedRig A to D") { context in
            let aToD = [RigSlot.rigA, .rigB, .rigC, .rigD].map(\.rawValue)
            let rigs = try context.fetch(FetchDescriptor<SavedRig>())
            return Dictionary(grouping: rigs) { $0.person.persistentModelID }.values
                .filter { $0.map(\.slotValue).sorted() != aToD }
                .reduce(0) { $0 + $1.count }
        }
    }

    /// One of a person's pedals for each press: a MIDI message by its
    /// kind, channel and number, a key by its code. Not a natural key the
    /// listing notes, which names one a model.
    private static var pedalTriggerKey: InvariantRule {
        InvariantRule(name: "key PedalAssignment (person, trigger)") { context in
            InvariantRule.sharing(
                try context.fetch(FetchDescriptor<PedalAssignment>()).map {
                    [
                        $0.person.persistentModelID, $0.triggerKindValue, $0.midiChannel,
                        $0.midiNumber, $0.keyCode,
                    ]
                })
        }
    }

    /// A MIDI pedal's press has a channel MIDI has, 1 to 16, and a number,
    /// 0 to 127, and no key; a key has a key's code and no channel or
    /// number.
    private static var pedalTriggerBroken: [Predicate<PedalAssignment>] {
        let key = PedalAssignment.TriggerKind.key.rawValue
        let highestKey = Int(UInt16.max)
        return [
            #Predicate {
                $0.triggerKindValue != key
                    && ($0.midiChannel == nil || $0.midiNumber == nil || $0.keyCode != nil)
            },
            #Predicate {
                ($0.midiChannel ?? 1) < 1 || ($0.midiChannel ?? 1) > 16
                    || ($0.midiNumber ?? 0) < 0 || ($0.midiNumber ?? 0) > 127
            },
            #Predicate {
                $0.triggerKindValue == key
                    && ($0.keyCode == nil || $0.midiChannel != nil || $0.midiNumber != nil)
            },
            #Predicate { ($0.keyCode ?? 0) < 0 || ($0.keyCode ?? 0) > highestKey },
        ]
    }
}
