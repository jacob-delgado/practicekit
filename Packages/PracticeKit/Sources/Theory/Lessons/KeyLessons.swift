extension TheoryLesson {
    /// The Keys chapter, in order: notes, intervals, the circle's sharps
    /// and flats, a key's chords, and finding a key on the neck.
    public static let keys = [
        TheoryLesson(
            id: "keys.notes", chapter: .keys, title: "Notes and half steps",
            text:
                "Each fret is a half step. Name every note on the low E string up to fret 12, then check yourself with the Fretboard cards.",
            hear: nil),
        TheoryLesson(
            id: "keys.intervals", chapter: .keys, title: "Intervals by sound and fret",
            text:
                "A perfect fifth is 7 frets; a major third is 4. Play each on one string and say what you hear, then check yourself with the Intervals cards. A fifth is also 2 frets up on the next string (3 from the G string to the B): play the two notes together and that's a power chord.",
            hear: Hear(
                label: "Hear a Fifth, Then a Major Third",
                sound: .melody([40, 47, 40, 44]))),
        TheoryLesson(
            id: "keys.sharps", chapter: .keys, title: "Each step clockwise adds a sharp",
            text:
                "Count five letter names starting on C (C D E F G) to reach G: G major is C major with F raised to F♯. The new sharp is always the new key's 7th note, a fret below its name: F♯ in G, C♯ in D, G♯ in A, so each sharp is a fifth above the last. The circle shows each key's count. Choose C, G, D and A on the circle and watch each new sharp appear on the neck below. After F♯'s six sharps the circle carries on in flats: D♭ major has five flats, the same notes as C♯ major's seven sharps.",
            hear: nil),
        TheoryLesson(
            id: "keys.flats", chapter: .keys, title: "Flat keys go the other way",
            text:
                "Counter-clockwise from C, each step adds a flat: F has B♭, B♭ adds E♭. The new flat is always the new key's 4th note, so each flat is a fourth above the last (B♭ E♭ A♭ D♭), and from B♭ on, a key is named by its next-to-last flat: E♭ major has B♭, E♭ and A♭.",
            hear: nil),
        TheoryLesson(
            id: "keys.chords", chapter: .keys, title: "Chords that live in a key",
            text:
                "The chord row shows the seven chords of the key you choose, each numbered by the note of the scale it starts on: upper case is major (I, IV, V), lower case minor (ii, iii, vi), and ° diminished (vii°). The button named for I, IV, V, I (in G major, Play G, C, D, G) plays home, away and home again.",
            hear: nil),
        TheoryLesson(
            id: "keys.find-any-key", chapter: .keys, title: "Find any key on the neck",
            text:
                "Show Degrees on the fretboard to see where 1 sits in every position, in any key.",
            hear: nil),
    ]
}
