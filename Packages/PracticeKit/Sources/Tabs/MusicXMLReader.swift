import Foundation

/// Reads the tab parts of a MusicXML score (score-partwise): the parts whose
/// notes carry a string and fret, as tab staves do. MusicXML numbers strings
/// from the highest, 1; ``Tab`` numbers them from the lowest, 0.
enum MusicXMLReader {
    /// The tab parts in `root`, or none when it has no tab.
    static func tabs(_ root: TabXML) throws -> [Tab] {
        guard root.name == "score-partwise" else { return [] }
        let title =
            root.child("work")?.value(of: "work-title") ?? root.value(of: "movement-title") ?? ""
        let names = Dictionary(
            root.child("part-list")?.children("score-part").compactMap { part in
                part.attributes["id"].map { ($0, part.value(of: "part-name") ?? "") }
            } ?? [],
            uniquingKeysWith: { first, _ in first })
        let budget = TabBudget()
        return try root.children("part").compactMap { part in
            guard !part.descendants("fret").isEmpty else { return nil }
            return try tab(
                part, title: title, name: names[part.attributes["id"] ?? ""] ?? "", budget)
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

    private static func tab(
        _ part: TabXML, title: String, name: String, _ budget: TabBudget
    )
        throws -> Tab
    {
        var state = State()
        var bars: [Tab.Bar] = []
        for measure in part.children("measure") {
            try budget.takeBar()
            bars.append(try bar(measure, &state, budget))
        }
        let tuning =
            state.tuning.count == state.strings
            ? (1...state.strings).compactMap { state.tuning[$0] }
            : Array(Tab.standard.prefix(state.strings))
        return Tab(
            title: title, part: name, tuning: tuning, tempo: state.tempo ?? 120, bars: bars)
    }

    /// Where a measure's reading is: the time cursor (in quarter notes,
    /// converted with the divisions in force at each element) and the bar
    /// so far.
    private struct Reading {
        var bar = Tab.Bar()
        var cursor = 0.0
        var chordStart = 0.0
        var endingCloses = false
        let budget: TabBudget

        /// The furthest a bar reaches, in quarter notes.
        static let reach = 64.0

        /// Moves the cursor, keeping it within the bar's reach.
        mutating func move(by quarters: Double) {
            cursor = min(max(cursor + quarters, 0), Self.reach)
        }
    }

    private static func bar(
        _ measure: TabXML, _ state: inout State, _ budget: TabBudget
    )
        throws -> Tab.Bar
    {
        var reading = Reading(budget: budget)
        for element in measure.children {
            try read(element, &reading, &state)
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
    private static func read(
        _ element: TabXML, _ reading: inout Reading, _ state: inout State
    )
        throws
    {
        switch element.name {
        case "attributes":
            read(attributes: element, &state)
        case "direction", "sound":
            let sound = element.name == "sound" ? element : element.child("sound")
            if state.tempo == nil,
                let tempo = sound?.attributes["tempo"].flatMap(Double.init)
                    .flatMap(Tab.plausibleTempo)
            {
                state.tempo = tempo
            }
        case "backup":
            reading.move(by: -duration(element, state))
        case "forward":
            reading.move(by: duration(element, state))
        case "barline":
            let closes = read(barline: element, into: &reading.bar, &state)
            reading.endingCloses = reading.endingCloses || closes
        case "note":
            try read(note: element, &reading, state)
        default:
            return
        }
    }

    /// A note or rest moves time on, unless it sounds with the one before
    /// (a chord) or is a grace note.
    private static func read(
        note element: TabXML, _ reading: inout Reading, _ state: State
    )
        throws
    {
        guard element.child("grace") == nil else { return }
        let duration = duration(element, state)
        let isChord = element.child("chord") != nil
        let start = isChord ? reading.chordStart : reading.cursor
        if !isChord {
            reading.chordStart = reading.cursor
            reading.move(by: duration)
        }
        if let note = note(element, start: start, duration: duration, state) {
            try reading.budget.takeNotes()
            reading.bar.notes.append(note)
        }
    }

    /// An element's duration in quarter notes: at most sixty-four, and
    /// nothing when it isn't a number.
    private static func duration(_ element: TabXML, _ state: State) -> Double {
        guard let value = Double(element.value(of: "duration") ?? ""), value.isFinite,
            value >= 0
        else { return 0 }
        return min(value / state.divisions, Reading.reach)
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
            (1...state.strings).contains(string), (0...36).contains(fret)
        else { return nil }
        let isTied = element.children("tie").contains { $0.attributes["type"] == "stop" }
        return Tab.Note(
            string: state.strings - string, fret: fret, start: start, length: duration,
            isTied: isTied)
    }

    private static func read(attributes: TabXML, _ state: inout State) {
        if let divisions = Double(attributes.value(of: "divisions") ?? ""),
            divisions.isFinite, divisions >= 1, divisions <= 100_000
        {
            state.divisions = divisions
        }
        if let time = attributes.child("time"),
            let beats = Int(time.value(of: "beats") ?? ""),
            let unit = Int(time.value(of: "beat-type") ?? ""), (1...64).contains(beats),
            Tab.beatUnits.contains(unit)
        {
            state.beats = beats
            state.beatUnit = unit
        }
        guard let details = attributes.child("staff-details") else { return }
        if let lines = Int(details.value(of: "staff-lines") ?? ""), (1...12).contains(lines) {
            state.strings = lines
        }
        for tuning in details.children("staff-tuning") {
            // Only a note a string could be tuned to: octaves -1 to 9, and
            // an alteration of up to two semitones either way.
            let alter = Double(tuning.value(of: "tuning-alter") ?? "0") ?? .nan
            guard let line = Int(tuning.attributes["line"] ?? ""), (1...12).contains(line),
                let step = tuning.value(of: "tuning-step"),
                let semitone = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][step],
                let octave = Int(tuning.value(of: "tuning-octave") ?? ""),
                (-1...9).contains(octave), alter.isFinite, (-2...2).contains(alter)
            else { continue }
            state.tuning[line] = (octave + 1) * 12 + semitone + Int(alter.rounded())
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
                let times = Int(repeatMark.attributes["times"] ?? "") ?? 2
                bar.endsRepeat = min(max(times, 1), 16)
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
