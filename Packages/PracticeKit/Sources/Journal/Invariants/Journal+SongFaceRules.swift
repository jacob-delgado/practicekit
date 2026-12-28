import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// The rules of a song's columns that mean one thing together.
extension Journal {
    static var songFaceRules: [InvariantRule] {
        [
            .face("key", of: SongRecord.self, keyBroken),
            .face("tuning", of: SongRecord.self, tuningBroken),
            .face("tab", of: SongRecord.self, tabBroken),
            .face("state", of: SongRecord.self, stateBroken),
            .face("cameIntoCanPlayAt", of: SongProgress.self, canPlayDateBroken),
            .face("reviews", of: SongProgress.self, reviewFactsBroken),
            .face("bar", of: SongRecord.self, barBroken),
            .face("tab", of: SongSetup.self, tabPartBroken),
            .face("speed", of: SongSetup.self, setupSpeedBroken),
            .face("key", of: SongSetup.self, setupKeyBroken),
            .face("volume", of: StemStrip.self, stripVolumeBroken),
            .face("place", of: TakeRecord.self, takePlaceBroken),
            .face("key", of: TakeRecord.self, takeKeyBroken),
            .face("tuning", of: TakeRecord.self, takeTuningBroken),
            lyricsRemovedRule,
            chordsRule,
        ]
    }

    /// A song with chords in time says where they came from: found, or
    /// a person's, by one of its two dates.
    private static var chordsRule: InvariantRule {
        InvariantRule(name: "face SongRecord.chords") { context in
            try context.fetch(
                FetchDescriptor<SongRecord>(
                    predicate: #Predicate { $0.chordsFoundAt == nil && $0.chordsCorrectedAt == nil }
                )
            ).count { !($0.timeline ?? []).isEmpty }
        }
    }

    /// Lyrics marked removed have no lines: keeping lines takes the mark
    /// away.
    private static var lyricsRemovedRule: InvariantRule {
        InvariantRule(name: "face SongRecord.lyrics") { context in
            try context.fetch(
                FetchDescriptor<SongRecord>(predicate: #Predicate { $0.lyricsRemovedAt != nil })
            ).count { !($0.lyricLines ?? []).isEmpty }
        }
    }

    /// Each chord of a song, typed, in time or given a shape, is spelled as
    /// `Chord(symbol:)` spells it now, so one chord is one symbol.
    static var chordRules: [InvariantRule] {
        [
            spelled(SongChord.self, \.symbol), spelled(TimelineChord.self, \.symbol),
            spelled(ChordShapeChoice.self, \.chordSymbol),
        ]
    }

    /// No row of `Model` has a chord `symbol` reads spelled otherwise than
    /// `Chord(symbol:)` spells it now.
    private static func spelled<Model: PersistentModel>(
        _: Model.Type, _ symbol: @escaping @MainActor (Model) -> String
    ) -> InvariantRule {
        let name = "face \(String(describing: Model.self)).chord"
        return InvariantRule(name: name, walksRows: true) { context in
            try context.fetch(FetchDescriptor<Model>()).count {
                Chord(symbol: symbol($0))?.symbol != symbol($0)
            }
        }
    }

    /// A song in Can play has the date it came into it, which its reviews
    /// count from.
    private static var canPlayDateBroken: [Predicate<SongProgress>] {
        let canPlay = SongProgress.Status.allCases.filter(\.canPlay).map(\.rawValue)
        return [#Predicate { canPlay.contains($0.statusValue) && $0.cameIntoCanPlayAt == nil }]
    }

    /// A song's whole reviews count from when it came into Can play: a
    /// stopped count only with a last review, none below zero, and no
    /// last review without that moment or before it.
    private static var reviewFactsBroken: [Predicate<SongProgress>] {
        let (never, ever) = (Date.distantFuture, Date.distantPast)
        return [
            #Predicate { $0.lastWholeReviewAt == nil && $0.wholeReviewsStoppedInARow != 0 },
            #Predicate { $0.wholeReviewsStoppedInARow < 0 },
            #Predicate { $0.cameIntoCanPlayAt == nil && $0.lastWholeReviewAt != nil },
            #Predicate { ($0.lastWholeReviewAt ?? never) < ($0.cameIntoCanPlayAt ?? ever) },
        ]
    }

    /// A song in the Trash says where its folder went there, and no other
    /// does.
    private static var stateBroken: [Predicate<SongRecord>] {
        let inTrash = SongRecord.State.Kind.inTrash.rawValue
        return [#Predicate { ($0.trashedPath == nil) == ($0.stateValue == inTrash) }]
    }

    /// The tuning is one this build names, and the band's capo is on a
    /// fret a capo goes on (``GuitarSetup/capoFrets``): none, or a fret up
    /// to the 12th.
    private static var tuningBroken: [Predicate<SongRecord>] {
        let tunings = GuitarTuning.allCases.map(\.rawValue)
        let (lowest, highest) = (GuitarSetup.capoFrets.lowerBound, GuitarSetup.capoFrets.upperBound)
        return [
            #Predicate { !tunings.contains($0.guitarTuningValue) },
            #Predicate { $0.recordedCapo < lowest || $0.recordedCapo > highest },
        ]
    }

    /// The tab is its identity, where bar 1 starts and the beats to each
    /// quarter note, all three or none: bar 1 in the recording, and some
    /// of its beats to a quarter.
    private static var tabBroken: [Predicate<SongRecord>] {
        [
            #Predicate { ($0.tabID == nil) != ($0.tabStartSeconds == nil) },
            #Predicate { ($0.tabID == nil) != ($0.tabBeatsPerQuarter == nil) },
            #Predicate { ($0.tabStartSeconds ?? 0) < 0 },
            #Predicate { ($0.tabBeatsPerQuarter ?? 1) <= 0 },
        ]
    }

    /// A person's part of a tab is kept with the tab it was chosen from,
    /// both or neither, and counts from the first, 0.
    private static var tabPartBroken: [Predicate<SongSetup>] {
        [
            #Predicate { ($0.tabID == nil) != ($0.tabPart == nil) },
            #Predicate { ($0.tabPart ?? 0) < 0 },
        ]
    }

    /// A bar holds a beat at least, and its accent falls on a click
    /// played, the first or after.
    private static var barBroken: [Predicate<SongRecord>] {
        [#Predicate { $0.beatsPerBar < 1 }, #Predicate { $0.accentOffset < 0 }]
    }

    /// A person's speed for a song is one the slider offers.
    private static var setupSpeedBroken: [Predicate<SongSetup>] {
        let (slowest, fastest) = (
            SongSettings.speedRange.lowerBound, SongSettings.speedRange.upperBound
        )
        return [#Predicate { $0.speed < slowest || $0.speed > fastest }]
    }

    /// A person's key for a song is one Key offers: an octave either way
    /// at most.
    private static var setupKeyBroken: [Predicate<SongSetup>] {
        let lowest = KeyShift.playable.lowerBound.semitones
        let highest = KeyShift.playable.upperBound.semitones
        return [#Predicate { $0.keyShiftSemitones < lowest || $0.keyShiftSemitones > highest }]
    }

    /// A fader's volume is a gain from silent up.
    private static var stripVolumeBroken: [Predicate<StemStrip>] {
        [#Predicate { $0.volume < 0 }]
    }

    /// A take starts within the song's tracks, and was recorded with the
    /// song playing.
    private static var takePlaceBroken: [Predicate<TakeRecord>] {
        [
            #Predicate { $0.sourceStartStemFrame < 0 },
            #Predicate { $0.speed <= 0 },
        ]
    }

    /// A take was recorded in a Key the player plays: an octave either
    /// way at most.
    private static var takeKeyBroken: [Predicate<TakeRecord>] {
        let lowest = KeyShift.playable.lowerBound.semitones
        let highest = KeyShift.playable.upperBound.semitones
        return [#Predicate { $0.keyShiftSemitones < lowest || $0.keyShiftSemitones > highest }]
    }

    /// A take's pull toward the tuner is none, or one Match Your Tuner
    /// makes: past what a tuner hears (``Theory/InTune/cents``), as one
    /// within it isn't made, and under a semitone, as the tuner's A
    /// moves at most 40 cents and a recording is measured within 50 of
    /// A = 440 Hz. Cents written as semitones break it.
    private static var takeTuningBroken: [Predicate<TakeRecord>] {
        let least = InTune.cents / 100
        return [
            #Predicate { $0.tuningCorrectionSemitones <= -1 || $0.tuningCorrectionSemitones >= 1 },
            #Predicate {
                $0.tuningCorrectionSemitones != 0 && $0.tuningCorrectionSemitones > -least
                    && $0.tuningCorrectionSemitones < least
            },
        ]
    }

    /// Each key, heard or chosen, is a home from 0 to 11 with a mode's
    /// raw value, or neither.
    private static var keyBroken: [Predicate<SongRecord>] {
        let modes: [String?] = Mode.allCases.map(\.rawValue)
        return [
            #Predicate { ($0.heardKeyHome == nil) != ($0.heardKeyModeValue == nil) },
            #Predicate { ($0.chosenKeyHome == nil) != ($0.chosenKeyModeValue == nil) },
            #Predicate { ($0.heardKeyHome ?? 0) < 0 || ($0.heardKeyHome ?? 0) > 11 },
            #Predicate { ($0.chosenKeyHome ?? 0) < 0 || ($0.chosenKeyHome ?? 0) > 11 },
            #Predicate { $0.heardKeyModeValue != nil && !modes.contains($0.heardKeyModeValue) },
            #Predicate { $0.chosenKeyModeValue != nil && !modes.contains($0.chosenKeyModeValue) },
        ]
    }
}
