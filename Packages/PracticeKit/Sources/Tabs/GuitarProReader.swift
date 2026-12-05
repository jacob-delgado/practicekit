import Foundation

/// Reads the fretted tracks of a Guitar Pro 7 or 8 score (GPIF, the XML
/// inside a .gp file). GPIF keeps each kind of thing in its own list and
/// links them by id: a master bar names each track's bar, a bar its voices,
/// a voice its beats, a beat its rhythm and notes. Strings count from the
/// lowest, 0, as in ``Tab``; the tuning lists pitches lowest first.
enum GuitarProReader {
    /// The tracks in `root` that have a tuning, or none.
    static func tabs(_ root: TabXML) -> [Tab] {
        guard root.name == "GPIF" else { return [] }
        let score = Score(root)
        let title = root.child("Score")?.value(of: "Title") ?? ""
        let tempo = firstTempo(root) ?? 120
        let tracks = root.child("Tracks")?.children("Track") ?? []
        return tracks.enumerated().compactMap { position, track in
            guard let tuning = tuning(of: track), !tuning.isEmpty else { return nil }
            let bars = score.barHeaders.map { header in
                score.bar(header, track: position, strings: tuning.count)
            }
            return Tab(
                title: title, part: track.value(of: "Name") ?? "", tuning: tuning, tempo: tempo,
                bars: bars)
        }
    }

    /// A track's tuning, lowest string first: on its staff (GP7 and 8) or
    /// on the track itself (GP6).
    private static func tuning(of track: TabXML) -> [Int]? {
        let property = track.descendants("Property").first { $0.attributes["name"] == "Tuning" }
        return property?.value(of: "Pitches")?.split(separator: " ").compactMap { Int($0) }
    }

    /// Quarter notes a minute at the first bar: GPIF gives a value and its
    /// unit, 1 an eighth to 5 a dotted half (2, a quarter, if missing).
    private static func firstTempo(_ root: TabXML) -> Double? {
        let automations = root.child("MasterTrack")?.child("Automations")?.children("Automation")
        guard
            let tempo = automations?.first(where: {
                $0.value(of: "Type") == "Tempo" && ($0.value(of: "Bar") ?? "0") == "0"
            }),
            let parts = tempo.value(of: "Value")?.split(separator: " "),
            let value = parts.first.flatMap({ Double($0) })
        else { return nil }
        let unit = parts.dropFirst().first.flatMap { Int($0) } ?? 2
        let quarters: [Int: Double] = [1: 0.5, 2: 1, 3: 1.5, 4: 2, 5: 3]
        return value * (quarters[unit] ?? 1)
    }

    /// The score's lists, by id.
    private struct Score {
        /// Each bar's time, repeats and endings, and every track's bar in it
        /// (GPIF's MasterBar).
        let barHeaders: [TabXML]
        let bars: [String: TabXML]
        let voices: [String: TabXML]
        let beats: [String: TabXML]
        let notes: [String: TabXML]
        let rhythms: [String: TabXML]

        init(_ root: TabXML) {
            func byID(_ list: String, _ item: String) -> [String: TabXML] {
                Dictionary(
                    (root.child(list)?.children(item) ?? []).compactMap { element in
                        element.attributes["id"].map { ($0, element) }
                    },
                    uniquingKeysWith: { first, _ in first })
            }
            barHeaders = root.child("MasterBars")?.children("MasterBar") ?? []
            bars = byID("Bars", "Bar")
            voices = byID("Voices", "Voice")
            beats = byID("Beats", "Beat")
            notes = byID("Notes", "Note")
            rhythms = byID("Rhythms", "Rhythm")
        }

        /// The track at `track`'s bar under `header`.
        func bar(_ header: TabXML, track: Int, strings: Int) -> Tab.Bar {
            var bar = Tab.Bar()
            let time = (header.value(of: "Time") ?? "4/4").split(separator: "/").compactMap {
                Int($0)
            }
            if time.count == 2, time[0] > 0, time[1] > 0 {
                bar.beats = time[0]
                bar.beatUnit = time[1]
            }
            if let repeatMark = header.child("Repeat") {
                bar.startsRepeat = repeatMark.attributes["start"] == "true"
                if repeatMark.attributes["end"] == "true" {
                    bar.endsRepeat = Int(repeatMark.attributes["count"] ?? "") ?? 2
                }
            }
            bar.endings = Set(
                (header.value(of: "AlternateEndings") ?? "").split(separator: " ").compactMap {
                    Int($0)
                })
            let ids = (header.value(of: "Bars") ?? "").split(separator: " ").map(String.init)
            guard ids.indices.contains(track), let written = bars[ids[track]] else { return bar }
            for voiceID in (written.value(of: "Voices") ?? "").split(separator: " ")
            where voiceID != "-1" {
                bar.notes += notes(in: String(voiceID), strings: strings)
            }
            bar.notes.sort { ($0.start, $0.string) < ($1.start, $1.string) }
            return bar
        }

        private func notes(in voiceID: String, strings: Int) -> [Tab.Note] {
            guard let voice = voices[voiceID] else { return [] }
            var cursor = 0.0
            var found: [Tab.Note] = []
            for beatID in (voice.value(of: "Beats") ?? "").split(separator: " ") {
                guard let beat = beats[String(beatID)], beat.child("GraceNotes") == nil else {
                    continue
                }
                let length =
                    beat.child("Rhythm")?.attributes["ref"]
                    .flatMap { rhythms[$0] }.map(Self.length) ?? 1
                for noteID in (beat.value(of: "Notes") ?? "").split(separator: " ") {
                    guard let note = notes[String(noteID)],
                        let fret = property(note, "Fret", "Fret"),
                        let string = property(note, "String", "String"),
                        (0..<strings).contains(string), fret >= 0
                    else { continue }
                    let isTied = note.child("Tie")?.attributes["destination"] == "true"
                    found.append(
                        Tab.Note(
                            string: string, fret: fret, start: cursor, length: length,
                            isTied: isTied))
                }
                cursor += length
            }
            return found
        }

        private func property(_ note: TabXML, _ name: String, _ field: String) -> Int? {
            note.child("Properties")?.children("Property")
                .first { $0.attributes["name"] == name }?
                .value(of: field).flatMap { Int($0) }
        }

        /// A rhythm's length in quarter notes, with its dots and tuplet.
        private static func length(_ rhythm: TabXML) -> Double {
            let values: [String: Double] = [
                "Long": 16, "DoubleWhole": 8, "Whole": 4, "Half": 2, "Quarter": 1, "Eighth": 0.5,
                "16th": 0.25, "32nd": 0.125, "64th": 0.0625, "128th": 0.03125,
            ]
            var length = values[rhythm.value(of: "NoteValue") ?? ""] ?? 1
            let dots = Int(rhythm.child("AugmentationDot")?.attributes["count"] ?? "") ?? 0
            var added = length
            for _ in 0..<max(0, min(dots, 3)) {
                added /= 2
                length += added
            }
            if let tuplet = rhythm.child("PrimaryTuplet"),
                let number = Double(tuplet.attributes["num"] ?? ""),
                let into = Double(tuplet.attributes["den"] ?? ""), number > 0, into > 0
            {
                length *= into / number
            }
            return length
        }
    }
}
