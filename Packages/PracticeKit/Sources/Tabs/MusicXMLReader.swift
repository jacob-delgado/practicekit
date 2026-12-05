import Foundation

/// Reads the tab parts of a MusicXML score (score-partwise): the parts whose
/// notes carry a string and fret, as tab staves do. MusicXML numbers strings
/// from the highest, 1; ``Tab`` numbers them from the lowest, 0.
enum MusicXMLReader {
    /// The tab parts in `root`, or none when it has no tab.
    static func tabs(_ root: TabXML) -> [Tab] {
        guard root.name == "score-partwise" else { return [] }
        let title =
            root.child("work")?.value(of: "work-title") ?? root.value(of: "movement-title") ?? ""
        let names = Dictionary(
            root.child("part-list")?.children("score-part").compactMap { part in
                part.attributes["id"].map { ($0, part.value(of: "part-name") ?? "") }
            } ?? [],
            uniquingKeysWith: { first, _ in first })
        return root.children("part").compactMap { part in
            guard !part.descendants("fret").isEmpty else { return nil }
            return tab(part, title: title, name: names[part.attributes["id"] ?? ""] ?? "")
        }
    }

    /// What carries from one measure to the next.
    private struct State {
        var divisions = 1.0
        var beats = 4
        var beatUnit = 4
        var strings = 6
        var tuning: [Int: Int] = [:]
        var tempo: Double?
        /// The first or second ending open now, if any.
        var ending: Set<Int> = []
    }

    private static func tab(_ part: TabXML, title: String, name: String) -> Tab {
        var state = State()
        var bars: [Tab.Bar] = []
        for measure in part.children("measure") {
            bars.append(bar(measure, &state))
        }
        let tuning =
            state.tuning.count == state.strings
            ? (1...state.strings).compactMap { state.tuning[$0] }
            : Array(Tab.standard.prefix(state.strings))
        return Tab(
            title: title, part: name, tuning: tuning, tempo: state.tempo ?? 120, bars: bars)
    }

    /// Where a measure's reading is: the time cursor and the bar so far.
    private struct Reading {
        var bar = Tab.Bar()
        var cursor = 0.0
        var chordStart = 0.0
        var endingCloses = false
    }

    private static func bar(_ measure: TabXML, _ state: inout State) -> Tab.Bar {
        var reading = Reading()
        for element in measure.children {
            read(element, &reading, &state)
        }
        var bar = reading.bar
        bar.endings.formUnion(state.ending)
        if reading.endingCloses { state.ending = [] }
        bar.beats = state.beats
        bar.beatUnit = state.beatUnit
        bar.notes.sort { ($0.start, $0.string) < ($1.start, $1.string) }
        return bar
    }

    /// Reads one element of a measure, in order.
    private static func read(_ element: TabXML, _ reading: inout Reading, _ state: inout State) {
        switch element.name {
        case "attributes":
            read(attributes: element, &state)
        case "direction", "sound":
            let sound = element.name == "sound" ? element : element.child("sound")
            if state.tempo == nil, let tempo = sound?.attributes["tempo"].flatMap(Double.init) {
                state.tempo = tempo
            }
        case "backup":
            reading.cursor -= Double(element.value(of: "duration") ?? "") ?? 0
        case "forward":
            reading.cursor += Double(element.value(of: "duration") ?? "") ?? 0
        case "barline":
            let closes = read(barline: element, into: &reading.bar, &state)
            reading.endingCloses = reading.endingCloses || closes
        case "note":
            read(note: element, &reading, state)
        default:
            return
        }
    }

    /// A note or rest moves time on, unless it sounds with the one before
    /// (a chord) or is a grace note.
    private static func read(note element: TabXML, _ reading: inout Reading, _ state: State) {
        guard element.child("grace") == nil else { return }
        let duration = Double(element.value(of: "duration") ?? "") ?? 0
        let isChord = element.child("chord") != nil
        let start = isChord ? reading.chordStart : reading.cursor
        if !isChord {
            reading.chordStart = reading.cursor
            reading.cursor += duration
        }
        if let note = note(element, start: start, duration: duration, state) {
            reading.bar.notes.append(note)
        }
    }

    private static func note(
        _ element: TabXML, start: Double, duration: Double, _ state: State
    )
        -> Tab.Note?
    {
        guard element.child("rest") == nil,
            let technical = element.child("notations")?.child("technical"),
            let string = Int(technical.value(of: "string") ?? ""),
            let fret = Int(technical.value(of: "fret") ?? ""),
            (1...state.strings).contains(string), fret >= 0
        else { return nil }
        let isTied = element.children("tie").contains { $0.attributes["type"] == "stop" }
        return Tab.Note(
            string: state.strings - string, fret: fret, start: start / state.divisions,
            length: duration / state.divisions, isTied: isTied)
    }

    private static func read(attributes: TabXML, _ state: inout State) {
        if let divisions = Double(attributes.value(of: "divisions") ?? ""), divisions > 0 {
            state.divisions = divisions
        }
        if let time = attributes.child("time"),
            let beats = Int(time.value(of: "beats") ?? ""),
            let unit = Int(time.value(of: "beat-type") ?? ""), beats > 0, unit > 0
        {
            state.beats = beats
            state.beatUnit = unit
        }
        guard let details = attributes.child("staff-details") else { return }
        if let lines = Int(details.value(of: "staff-lines") ?? ""), (1...12).contains(lines) {
            state.strings = lines
        }
        for tuning in details.children("staff-tuning") {
            guard let line = Int(tuning.attributes["line"] ?? ""),
                let step = tuning.value(of: "tuning-step"),
                let semitone = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][step],
                let octave = Int(tuning.value(of: "tuning-octave") ?? "")
            else { continue }
            let alter = Int(Double(tuning.value(of: "tuning-alter") ?? "") ?? 0)
            state.tuning[line] = (octave + 1) * 12 + semitone + alter
        }
    }

    /// Reads a repeat and an ending; true when an ending closes here.
    private static func read(
        barline: TabXML, into bar: inout Tab.Bar, _ state: inout State
    )
        -> Bool
    {
        if let repeatMark = barline.child("repeat") {
            if repeatMark.attributes["direction"] == "forward" {
                bar.startsRepeat = true
            } else {
                bar.endsRepeat = Int(repeatMark.attributes["times"] ?? "") ?? 2
            }
        }
        guard let ending = barline.child("ending") else { return false }
        if ending.attributes["type"] == "start" {
            state.ending = Set(
                (ending.attributes["number"] ?? "")
                    .split { $0 == "," || $0 == " " }
                    .compactMap { Int($0) })
            return false
        }
        return true
    }
}
