import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// How one person set one song up in the player: its mix, speed, key,
/// tuning correction and click, the shape they play each chord in, the
/// rig each section plays with, and the part of its tab shown, theirs
/// alone. Made by the first write of any part of it; a part never
/// written holds the defaults.
@Model
final class SongSetup {
    /// The identity.
    var id = UUID()
    /// Whose it is, one way.
    var person: Person
    /// The song, one way.
    var song: SongRecord
    /// The playback speed; 1 is as recorded. Kept within the slider's
    /// range (``SongSettings/speedRange``).
    var speed = 1.0
    /// How far the song is moved from its recorded key, in semitones, up
    /// when positive: an octave either way at most, as Key moves it
    /// (``KeyShift/playable``).
    var keyShiftSemitones = 0
    /// Whether the recording's tuning is pulled to the tuner's A, as set
    /// in Settings › Advanced (Match Your Tuner).
    var correctsTuning = true
    /// Whether the song's own click is on, and how loud it plays while
    /// on, kept while it is off.
    var isClickOn = false
    var clickLevel = Double(SongClickSetting.startingLevel)
    /// When the person last kept the player's settings; nil while they
    /// never have, and the columns above hold ``SongSettings``' defaults.
    var settingsChangedAt: Date?
    /// Each stem's fader strip; a stem with none plays at its defaults.
    @Relationship(deleteRule: .cascade, inverse: \StemStrip.setup)
    var strips: [StemStrip]? = []
    /// The shape chosen for each of the song's chords.
    @Relationship(deleteRule: .cascade, inverse: \ChordShapeChoice.setup)
    var shapes: [ChordShapeChoice]? = []
    /// How the rig changes during the song, as a
    /// ``SectionRigs/RigSwitching`` raw value; nil by section, as set by
    /// no one.
    var rigSwitchingValue: String?
    /// The part of the song's tab shown, by its position in the file,
    /// with the tab it was chosen from: both or neither. A tab adopted
    /// since shows its first part.
    var tabID: UUID?
    var tabPart: Int?
    /// The rig chosen for each of the song's sections with one.
    @Relationship(deleteRule: .cascade, inverse: \SectionRig.setup)
    var sectionRigs: [SectionRig]? = []

    /// `person`'s setup of `song`, as recorded.
    init(person: Person, song: SongRecord) {
        self.person = person
        self.song = song
    }

    /// The player's settings, as kept; the bar is the song's.
    var settings: SongSettings {
        var settings = SongSettings()
        settings.strips = Dictionary(
            (strips ?? []).compactMap { strip in strip.stem.map { ($0, strip.settings) } },
            uniquingKeysWith: { first, _ in first })
        settings.speed = speed
        settings.keyShift = KeyShift(semitones: keyShiftSemitones)
        settings.correctsTuning = correctsTuning
        var click = SongClickSetting()
        click.level = Float(clickLevel)
        if isClickOn { click.turnOn() }
        settings.click = click
        return settings
    }

    /// How the rig changes during the song: by section unless the person
    /// chose their pedal, or a way this build doesn't know.
    var rigSwitching: SectionRigs.RigSwitching {
        get { rigSwitchingValue.flatMap(SectionRigs.RigSwitching.init(rawValue:)) ?? .bySection }
        set { rigSwitchingValue = newValue.rawValue }
    }

    /// Keeps `settings` but for its strips, which ``StemStrip`` rows
    /// hold, as changed at `date`: the speed and the key within what the
    /// player offers.
    func keepColumns(of settings: SongSettings, at date: Date) {
        speed = Self.playable(settings.speed)
        keyShiftSemitones = Self.playable(settings.keyShift).semitones
        correctsTuning = settings.correctsTuning
        isClickOn = settings.click.isOn
        clickLevel = Double(settings.click.level)
        settingsChangedAt = date
    }
}

extension SongSetup {
    /// `speed` within the slider's range; as recorded, 1, for what is no
    /// number.
    fileprivate static func playable(_ speed: Double) -> Double {
        guard speed.isFinite else { return 1 }
        let range = SongSettings.speedRange
        return min(max(speed, range.lowerBound), range.upperBound)
    }

    /// `shift` within what Key offers.
    fileprivate static func playable(_ shift: KeyShift) -> KeyShift {
        min(max(shift, KeyShift.playable.lowerBound), KeyShift.playable.upperBound)
    }
}

/// One stem's fader strip in a person's setup of a song.
@Model
final class StemStrip {
    /// The identity.
    var id = UUID()
    /// The setup it is part of.
    var setup: SongSetup
    /// The stem, as a ``Stem`` raw value.
    var stemValue = Stem.other.rawValue
    /// Linear gain, 0 (silent) to 1 (as separated); above 1 boosts.
    /// Never below 0.
    var volume = 1.0
    var isMuted = false
    var isSoloed = false
    /// Where the stem sits between the speakers, as a ``Placement`` raw
    /// value.
    var placementValue = Placement.center.rawValue

    /// `stem`'s strip in `setup`, at its defaults.
    init(setup: SongSetup, stem: Stem) {
        self.setup = setup
        stemValue = stem.rawValue
    }

    /// The stem; nil for one this build doesn't know.
    var stem: Stem? { Stem(rawValue: stemValue) }

    /// The strip's settings; centered for a placement this build doesn't
    /// know, which a later build of the same journal version may keep (a
    /// raw value added), and which stays until another is chosen, so this
    /// build never writes over it with what it only reads it as. No test
    /// writes one, as ``Placement`` is closed and the strip internal.
    var settings: StemSettings {
        get {
            var settings = StemSettings()
            settings.volume = Float(volume)
            settings.isMuted = isMuted
            settings.isSoloed = isSoloed
            settings.placement = Placement(rawValue: placementValue) ?? .center
            return settings
        }
        set {
            volume = Self.gain(newValue.volume)
            isMuted = newValue.isMuted
            isSoloed = newValue.isSoloed
            if Placement(rawValue: placementValue) != nil || newValue.placement != .center {
                placementValue = newValue.placement.rawValue
            }
        }
    }
}

extension StemStrip {
    /// Makes the row `stem`'s strip at its defaults, as a new row for
    /// `stem` would be, a placement this build doesn't know included.
    func reset(to stem: Stem) {
        stemValue = stem.rawValue
        placementValue = Placement.center.rawValue
        settings = StemSettings()
    }

    /// `volume` as a gain from silent, 0, up; as separated, 1, for what is
    /// no number.
    fileprivate static func gain(_ volume: Float) -> Double {
        guard volume.isFinite else { return 1 }
        return Double(max(volume, 0))
    }
}
