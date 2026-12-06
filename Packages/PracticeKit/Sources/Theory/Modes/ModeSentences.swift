extension ModeGuide {
    /// How the mode turns major or minor on its home into its parent key's
    /// notes: "G Mixolydian is G major with F♯ lowered to F: the notes of C
    /// major." None for major and minor themselves.
    public static func bridge(of scale: ModalScale) -> String? {
        let mode = scale.mode
        guard !mode.isYardstick else { return nil }
        let raises = zip(mode.intervals, mode.yardstick.intervals).filter { $0 != $1 }.map {
            $0 > $1
        }
        let moves = zip(scale.changes, raises).map { change, raised in
            "\(change.instead) \(raised ? "raised" : "lowered") to \(change.note)"
        }
        let yardstick = "\(scale.notes[0]) \(mode.isMajor ? "major" : "minor")"
        return
            "\(scale.name) is \(yardstick) with \(moves.joined(separator: " and ")): the notes of \(scale.parent.name)."
    }

    /// Why a mode on a black key is written as it is, against its other
    /// name: "Written C♯, not D♭: 5 sharps instead of 7 flats." When both
    /// need as many, the circle's name is kept and the other is offered.
    /// None on a white key.
    public static func respelling(of scale: ModalScale) -> String? {
        let sharpName = scale.home.name(flats: false)
        let flatName = scale.home.name(flats: true)
        guard sharpName != flatName else { return nil }
        let written = scale.notes[0]
        let other = written == sharpName ? flatName : sharpName
        let otherNotes = ModalScale(home: scale.home, mode: scale.mode, writtenAs: other).notes
        if otherNotes.contains(where: { $0.contains("𝄪") || $0.contains("𝄫") }) {
            let double = other == sharpName ? "sharp" : "flat"
            return
                "Written \(written), not \(other): \(other) \(scale.mode.name) would need a double \(double)."
        }
        let these = Accidentals(scale.notes)
        let those = Accidentals(otherNotes)
        return these.count < those.count
            ? "Written \(written), not \(other): \(these) instead of \(those)."
            : "Also written \(other) \(scale.mode.name), with \(those) instead of \(these)."
    }
}

/// How many sharps or flats a spelled scale has, in words: "5 sharps".
private struct Accidentals: CustomStringConvertible {
    let count: Int
    let kind: String

    init(_ notes: [String]) {
        count = notes.filter { $0.contains("♯") || $0.contains("♭") }.count
        kind = notes.contains { $0.contains("♯") } ? "sharp" : "flat"
    }

    var description: String { "\(count) \(kind)\(count == 1 ? "" : "s")" }
}
