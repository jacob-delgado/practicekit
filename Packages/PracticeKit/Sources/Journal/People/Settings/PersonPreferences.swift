import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// A person's ``Person/Preferences``, a column each, theirs alone: made
/// from the defaults by their first change, so one row a person at most
/// (`docs/data-model.md`, *PersonPreferences*). `package`, for a test to
/// break its face from another context.
@Model
package final class PersonPreferences {
    /// How the guitar input is kept: one input, or the first two together.
    enum GuitarInputKind: String, CaseIterable {
        /// One input, by its index.
        case single
        /// Inputs 1 and 2, a stereo pedal's.
        case stereoPair
    }

    /// The identity.
    package var id = UUID()
    /// Whose preferences they are, one way.
    var person: Person
    /// When they last changed one.
    var changedAt = Date.now
    /// The appearance, as a ``Person/Preferences/Appearance`` raw value.
    var appearanceValue = Person.Preferences().appearance.rawValue
    /// The guitar input's kind, as a ``GuitarInputKind`` raw value.
    var guitarInputKindValue = GuitarInputKind.single.rawValue
    /// One input's index, 0 for input 1; nil for the pair.
    package var guitarInputIndex: Int? = 0
    var playsStepChime = Person.Preferences().playsStepChime
    var plansBreaks = Person.Preferences().plansBreaks
    var opensOnTuner = Person.Preferences().opensOnTuner
    var songVolume = Person.Preferences().songVolume
    var loopLeadInBar = Person.Preferences().loopLeadInBar
    var loopRestSeconds = Person.Preferences().loopRestSeconds
    var showsLooper = Person.Preferences().showsLooper
    var rigControlsAsSliders = Person.Preferences().rigControlsAsSliders
    var pitchOfAHertz = Person.Preferences().pitchOfAHertz
    var showsBlockKey = Person.Preferences().showsBlockKey
    /// The Theory chapter Learn opens on, as a ``TheoryLesson/Chapter``
    /// raw value; nil for their path's.
    var theoryViewValue: String?
    /// The sound input they chose, one way, a choice: nil for the Mac's.
    @Relationship(deleteRule: .nullify) var inputDevice: SoundDeviceRecord?
    /// The sound output they chose, one way, a choice: nil for the Mac's.
    @Relationship(deleteRule: .nullify) var outputDevice: SoundDeviceRecord?

    /// `person`'s preferences, `preferences` as they are, changed at
    /// `date`.
    init(person: Person, preferences: Person.Preferences, at date: Date) {
        self.person = person
        keep(preferences, at: date)
    }

    /// Their preferences. A value this build doesn't know never reaches
    /// here: the open refuses a journal holding one
    /// (``Journal/OpenFailure/newer``).
    var preferences: Person.Preferences {
        var preferences = Person.Preferences()
        preferences.appearance = .init(rawValue: appearanceValue) ?? preferences.appearance
        preferences.guitarInput = guitarInput ?? preferences.guitarInput
        preferences.playsStepChime = playsStepChime
        preferences.plansBreaks = plansBreaks
        preferences.opensOnTuner = opensOnTuner
        preferences.songVolume = songVolume
        preferences.loopLeadInBar = loopLeadInBar
        preferences.loopRestSeconds = loopRestSeconds
        preferences.showsLooper = showsLooper
        preferences.rigControlsAsSliders = rigControlsAsSliders
        preferences.pitchOfAHertz = pitchOfAHertz
        preferences.showsBlockKey = showsBlockKey
        preferences.theoryView = theoryViewValue.flatMap(TheoryLesson.Chapter.init)
        preferences.inputDevice = inputDevice?.chosen
        preferences.outputDevice = outputDevice?.chosen
        return preferences
    }

    /// Keeps `preferences`, changed at `date`: every field but the sound
    /// devices, which a choice of its own writes.
    func keep(_ preferences: Person.Preferences, at date: Date) {
        changedAt = date
        appearanceValue = preferences.appearance.rawValue
        switch preferences.guitarInput {
        case .single(let index):
            (guitarInputKindValue, guitarInputIndex) = (GuitarInputKind.single.rawValue, index)
        case .stereoPair:
            (guitarInputKindValue, guitarInputIndex) = (GuitarInputKind.stereoPair.rawValue, nil)
        }
        (playsStepChime, plansBreaks) = (preferences.playsStepChime, preferences.plansBreaks)
        (opensOnTuner, songVolume) = (preferences.opensOnTuner, preferences.songVolume)
        (loopLeadInBar, loopRestSeconds) = (preferences.loopLeadInBar, preferences.loopRestSeconds)
        (showsLooper, rigControlsAsSliders) = (
            preferences.showsLooper, preferences.rigControlsAsSliders
        )
        (pitchOfAHertz, showsBlockKey) = (preferences.pitchOfAHertz, preferences.showsBlockKey)
        theoryViewValue = preferences.theoryView?.rawValue
    }

    /// The guitar input kept; nil for a kind this build doesn't know, or
    /// a single input without its index, which the face refuses.
    private var guitarInput: InputChannel? {
        switch GuitarInputKind(rawValue: guitarInputKindValue) {
        case .single: guitarInputIndex.map(InputChannel.single)
        case .stereoPair: .stereoPair
        case nil: nil
        }
    }
}
