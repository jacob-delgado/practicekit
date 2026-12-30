extension TheoryLesson {
    /// The Keys chapter, in order: notes, the major scale's steps, the
    /// intervals its numbers name, the circle's sharps and flats, the
    /// relative minor, a key's chords, and finding a key on the neck.
    public static let keys = [
        TheoryLesson(
            id: "keys.notes", chapter: .keys, title: "Notes and half steps",
            text:
                "Each fret is a half step, and two frets a whole step. Letter names are a whole step apart, with a sharp or flat between, except E to F and B to C, a half step with nothing between: the low E string runs E, F at fret 1, F♯ at 2, G at 3. Name every note on the low E and A strings up to fret 12, then check yourself with the Fretboard cards.",
            hear: nil, figure: .naturalNotes),
        TheoryLesson(
            id: "keys.major-scale", chapter: .keys, title: "The major scale’s steps",
            text:
                "A major scale climbs from home to home in seven steps: whole, whole, half, whole, whole, whole, half (W-W-H-W-W-W-H), or 2, 2, 1, 2, 2, 2 and 1 frets on one string. Number its notes from home, 1 to 7, and the 8th is home again: the half steps fall from 3 to 4 and from 7 to 8. C major is the natural notes: lesson 1’s E to F and B to C are its 3 to 4 and 7 to 8. From G, the same steps need F♯ for the half step from 7 to 8: G is 1, A 2, B 3, C 4, D 5, E 6, F♯ 7, F♯ not G♭ because a key writes each letter once, which is why G major has a sharp. Play it up the low E string from the open string, as drawn, saying each number: that is E major.",
            hear: Hear(
                label: "Hear E Major Up the Low E String",
                sound: .melody([40, 42, 44, 45, 47, 49, 51, 52])),
            figure: .majorScaleSteps),
        TheoryLesson(
            id: "keys.intervals", chapter: .keys, title: "Intervals by sound and fret",
            text:
                "Intervals take their names from the major scale’s numbers, counted from the lower note: a perfect fifth is 7 frets, up to the scale’s 5th, and a perfect fourth 5, to its 4th. A major third is 4 frets, to its 3rd, and a minor third 3: the third makes a chord major or minor. Play each on one string and listen: the fifth is the leap that starts “Twinkle, Twinkle, Little Star”, the fourth the first two notes of “Here Comes the Bride”, the major third the first two notes of “When the Saints Go Marching In”, and the minor third the first two notes of “Greensleeves”. Then check yourself with the Intervals cards. A fifth is also 2 frets up on the next thinner string: play the two notes together and that’s a power chord. A fourth is the same fret on the next thinner string, as you tune. From the G string to the B, add a fret to each.",
            hear: Hear(
                label: "Hear a Fifth, Then a Major Third",
                sound: .melody([40, 47, 40, 44]))),
        TheoryLesson(
            id: "keys.sharps", chapter: .keys, title: "Each step clockwise adds a sharp",
            text:
                "Count five letter names starting on C (C D E F G) to reach G: G major is C major with F raised to F♯. The new sharp is always the new key’s 7th note, a fret below its home note: F♯ in G, C♯ in D, G♯ in A, so each sharp is a fifth above the last. F♯ major’s sixth sharp is E♯, played at F’s fret: a key writes each letter once, so F♯ major’s 7th is E♯, not F. The circle shows each key’s count. Choose C, G, D and A on the circle: each key’s line names its sharps, the newest last. After F♯’s six sharps the circle carries on in flats: D♭ major has five flats, the same sounds on the same frets as C♯ major’s seven sharps.",
            hear: nil),
        TheoryLesson(
            id: "keys.flats", chapter: .keys, title: "Flat keys go the other way",
            text:
                "Counterclockwise from C, each step adds a flat: F major has B♭, and B♭ major adds E♭. The new flat is always the new key’s 4th note, 5 frets above its home note (count four letter names: F G A B♭), so each flat is a fourth above the last (B♭ E♭ A♭ D♭). From B♭ on, a key is named by its next-to-last flat: E♭ major has B♭, E♭ and A♭.",
            hear: nil),
        TheoryLesson(
            id: "keys.relative-minor", chapter: .keys,
            title: "Every major key has a relative minor",
            text:
                "Each major key shares its notes with a minor key, its relative minor, on the circle’s inner ring: the same seven notes with home on the 6th, 3 frets below the major’s home. E minor is G major’s notes from E to E: natural minor, the plain minor scale. The A minor pentatonic you know uses C major’s notes. On the circle each minor key sits inside its relative major, and choosing either shows those notes.",
            // G major's notes over G, then the same notes from E over E.
            hear: Hear(
                label: "Hear G Major’s Notes over G, Then over E",
                sound: .overDrones([
                    [55, 57, 59, 60, 62, 64, 66, 67], [52, 54, 55, 57, 59, 60, 62, 64],
                ]))),
        TheoryLesson(
            id: "keys.chords", chapter: .keys, title: "Chords that live in a key",
            text:
                "The chord row shows the seven chords of the key you choose. Each stacks every other note of the scale, 1, 3 and 5 from its root, and is numbered by the scale note it’s built on: upper case is major (I, IV, V), lower case minor (ii, iii, vi), and ° diminished (vii°). Three notes stacked so are a triad; stack one more, the 7, and it’s a seventh chord: Sevenths over the chord row shows them, Gmaj7 on I and D7 on V. A chord written 7 alone, D7 or A7, has a ♭7th, a fret below the 7th of its root’s own major scale: D major’s 7th is C♯, so D7 holds C, G major’s own note, which is why D7 fits G as its V. One written maj7 has that major scale’s 7th itself: Gmaj7 holds F♯. From a chord’s 1 to its 3 is 4 frets in a major chord and 3 in a minor one: G to B in G, E to G in Em. Em, G major’s vi chord, is its relative minor’s home chord. A minor key’s chords are numbered against the major on its home: Em is i, and E minor’s G, C and D are ♭III, ♭VI and ♭VII, a fret below E major’s G♯, C♯ and D♯. In G major, Hear G, C, D, G plays I, IV, V and I: home, away and home again. Hear the Four-Chord Loop plays I, V, vi and IV, G, D, Em and C in G major: the loop of four chords so many songs ride. Play I, IV, V, I with open chords in G (G – C – D – G), then D (D – G – A – D), then A (A – D – E – A).",
            hear: nil),
        TheoryLesson(
            id: "keys.find-any-key", chapter: .keys, title: "Find any key on the neck",
            text:
                "Show Degrees on the fretboard to see where 1, home, sits in any key. Choose D and find every 1 on the low E and A strings: those are where a shape starts. A shape with no open strings slides: put its home on the new home note and it plays the new key. Your A minor pentatonic box 1 starts on A, fret 5 of the low E string: slid down to fret 3, it starts on G and plays G minor pentatonic.",
            hear: nil),
        TheoryLesson(
            id: "keys.find-a-songs-key", chapter: .keys, title: "Find a song’s key",
            text:
                "A song’s key is where it rests. Play along and listen for the chord it rests on, the one it ends on and keeps coming back to: that is its home chord, I in a major key, i in a minor one. Then choose that key on the circle: most or all of the song’s chords are in its chord row. A song that plays G, C, D and Em and keeps coming back to G is in G major: its row holds all four, I, IV, V and vi. One that keeps coming back to Em is in E minor, the same row from E. One chord outside the row, as E or E7 in a song in A minor (the major V, its G♯ pulling up to A), doesn’t change the key. Try it on one of your own songs, then choose the key you found: under its chords, “Your songs that use” its notes lists the songs the app hears in it.",
            hear: nil),
    ]
}
