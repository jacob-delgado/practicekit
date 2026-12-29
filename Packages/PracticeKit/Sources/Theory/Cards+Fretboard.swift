import Foundation

/// The Fretboard deck: the natural notes on each string, frets 0 to 12,
/// each answer counted out from a landmark a player finds without
/// counting.
extension Cards {
    private static let stringNames = ["high E", "B", "G", "D", "A", "low E"]

    /// Open string `number` (1 the high E) by its number, the thinnest and
    /// thickest said so, for asking its note: its name would give it away.
    public static func openString(_ number: Int) -> String { openStrings[number - 1] }

    private static let openStrings = [
        "the open 1st string (the thinnest)", "the open 2nd string", "the open 3rd string",
        "the open 4th string", "the open 5th string", "the open 6th string (the thickest)",
    ]
    /// The Fretboard deck in an order of the day, string by string: the
    /// low E string's cards first and then the A string's, where a
    /// beginner learns root notes for barre and power chords; then the
    /// high e, the low E's notes again; then D and G together, where the
    /// octave shapes from the low strings land; then B, tuned apart. On
    /// each, its landmarks first, the open string, the dotted frets and the
    /// 12th, which the rest are counted from.
    public static func fretboardInDailyOrder(
        on date: Date, pass: Int = 0, calendar: Calendar = .current
    ) -> [Card] {
        let strings = [[6], [5], [1], [4, 3], [2]]
        return strings.flatMap { group in
            let cards = group.flatMap(fretboard(onString:))
            let landmarks = cards.filter(isAtALandmark)
            let rest = cards.filter { !isAtALandmark($0) }
            return [landmarks, rest].flatMap {
                inDailyOrder($0, on: date, pass: pass, calendar: calendar)
            }
        }
    }

    /// The frets a player finds without counting: the open string, the
    /// dotted frets and the 12th, an octave up.
    private static let landmarkFrets: Set = [0, 3, 5, 7, 9, 12]

    private static func isAtALandmark(_ card: Card) -> Bool {
        place(of: card).map { landmarkFrets.contains($0.fret) } == true
    }

    /// Where on the neck a Fretboard card asks about; nil for another card.
    public static func place(of card: Card) -> FretNote? { fretboardPlaces[card.id] }

    /// Each Fretboard card's place on the neck, by its ID.
    private static let fretboardPlaces: [String: FretNote] = Dictionary(
        uniqueKeysWithValues: (1...6).flatMap { string in
            (0...12).compactMap { fret in
                fretboardCard(string: string, fret: fret).map {
                    ($0.id, FretNote(string: string, fret: fret, finger: nil))
                }
            }
        })

    /// The natural notes on each string, frets 0 to 12.
    static var fretboard: [Card] { (1...6).flatMap(fretboard(onString:)) }

    /// The natural notes on string `string` (1 the high E), frets 0 to 12.
    private static func fretboard(onString string: Int) -> [Card] {
        (0...12).compactMap { fretboardCard(string: string, fret: $0) }
    }

    /// The card asking the note at `fret` on `string`; nil for a sharp or
    /// flat, which the deck leaves out.
    private static func fretboardCard(string: Int, fret: Int) -> Card? {
        let name = Fretboard.pitch(string: string, fret: fret).name()
        guard name.count == 1 else { return nil }
        let place =
            fret == 0
            ? openString(string)
            : "fret \(fret) on the \(stringNames[string - 1]) string"
        return card(
            .fretboard, "\(string)-\(fret)", "Which note is \(place)?", name,
            .melody([Fretboard.openStrings[string - 1] + fret]),
            explanation: explanation(string: string, fret: fret))
    }

    /// How the note at `fret` on `string` is found: counted out, then,
    /// where it's the next string's open note, that it's the note that
    /// string is tuned to, and on the high E string, that its notes are
    /// the low E string's, which the deck asks first.
    private static func explanation(string: Int, fret: Int) -> String? {
        let count = counting(string: string, fret: fret)
        let asides = [
            isTuningNote(string: string, fret: fret)
                ? "It’s the next string’s open note, as you tune." : nil,
            string == 1 ? "The same as the low E string, two octaves up." : nil,
        ].compactMap(\.self)
        guard !asides.isEmpty else { return count }
        return ((count.map { [$0 + "."] } ?? []) + asides).joined(separator: " ")
    }

    /// Whether `fret` on `string` is the next thinner string's open note,
    /// the note a guitarist tunes that string to: fret 5, or fret 4 on the
    /// G string, under the B.
    private static func isTuningNote(string: Int, fret: Int) -> Bool {
        string > 1 && fret == (string == 3 ? 4 : 5)
    }

    /// How the note at `fret` on `string` is counted out, a fret a half
    /// step, up from the nearest landmark below it whose note is natural,
    /// so known by name: "From fret 7, B: C (fret 8), C♯ (fret 9), D
    /// (fret 10)". Fret 12 is the open string's note again; an open
    /// string counts nothing.
    private static func counting(string: Int, fret: Int) -> String? {
        let open = Fretboard.pitch(string: string, fret: 0).name()
        guard fret != 12 else { return "Fret 12 is the open string's \(open), an octave up" }
        guard
            let from = landmarkFrets.filter({
                $0 < fret && Fretboard.pitch(string: string, fret: $0).name().count == 1
            }).max()
        else { return nil }
        let start =
            from == 0
            ? "the open string, \(open)"
            : "fret \(from), \(Fretboard.pitch(string: string, fret: from).name())"
        let steps = (from + 1...fret).map {
            "\(Fretboard.pitch(string: string, fret: $0).name()) (fret \($0))"
        }
        return "From \(start): \(steps.joined(separator: ", "))"
    }
}
