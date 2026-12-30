import Library
import PracticeVocabulary
import SwiftUI
import Tabs
import Theory
import UniformTypeIdentifiers

/// The song's tab under the waveform (View › Show Tab), scrolling with the
/// song: the highest string on top, each note's fret on its string, the bar
/// playing marked, and the song's chords over the bars. Bar 1 is set to
/// start at the play position; loops can be set by bar number.
struct TabPanel: View {
    let model: PlayerModel
    @State private var isLoopingBars = false

    private var lane: TabLane { model.tabLane }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let sync = lane.sync, let tab = lane.tab {
                // Remove in the tab's menu, and VoiceOver's actions on the
                // heading, not a trash can beside it that one stray click
                // empties.
                TabStaff(model: model, tab: tab, sync: sync)
                    .contextMenu {
                        Button("Remove Tab", role: .destructive) { lane.remove() }
                    }
                timing
                TabFitNote(model: model, tab: tab)
            } else if lane.adopted == nil {
                if let removal = lane.removal {
                    RemovedTabNote(removal: removal, offersUndo: lane.offersUndoRemove)
                }
                Text(
                    "No tab yet. Import a Guitar Pro 7 or 8 (.gp) or MusicXML (.musicxml, .mxl) file: tab websites offer them to download, and Guitar Pro and MuseScore save them. Have an older .gp5 or .gpx? Open it in MuseScore (free) and export it as MusicXML. Tabs found online are often wrong in places: check them by ear."
                )
            }
            if let problem = lane.problem {
                TintedIconLabel.problem(problem)
                    .font(.callout)
            }
        }
        .fileImporter(isPresented: Bindable(lane).isChoosingFile, allowedContentTypes: Self.types) {
            if case .success(let url) = $0 { lane.importTab(from: url) }
        }
        .sheet(isPresented: $isLoopingBars) {
            if let sync = lane.sync {
                LoopBarsSheet(bars: sync.bars.map(\.number).max() ?? 1) { first, last in
                    if let span = sync.span(fromBar: first, toBar: last) {
                        model.setLoop(span)
                        model.seek(toSeconds: span.lowerBound)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Tab").font(.headline)
                .accessibilityActions {
                    if lane.adopted != nil {
                        Button("Remove Tab") { lane.remove() }
                    }
                }
            if let sync = lane.sync {
                TabBarNow(model: model, sync: sync)
            }
            if lane.parts.count > 1 {
                Picker("Part", selection: Binding(get: { lane.part }, set: lane.choosePart)) {
                    ForEach(Array(lane.parts.prefix(6).enumerated()), id: \.offset) { index, tab in
                        Text(tab.part.isEmpty ? "Part \(index + 1)" : tab.part).tag(index)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Spacer()
            if lane.adopted == nil {
                Button("Import Tab…") { lane.isChoosingFile = true }
            } else if lane.tab == nil {
                // Its file couldn't be read: bring it in again.
                Button("Import Tab Again…") { lane.isChoosingFile = true }
            }
        }
    }

    /// Lining the tab up with the song, and looping by bar.
    @ViewBuilder
    private var timing: some View {
        if let adopted = lane.adopted {
            HStack {
                Picker(
                    "Bar length",
                    selection: Binding(
                        get: { adopted.beatsPerQuarter }, set: lane.setBeatsPerQuarter)
                ) {
                    Text("Half").tag(0.5)
                    Text("Matches Song").tag(1.0)
                    Text("Double").tag(2.0)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .help(
                    "Makes the tab's bars half or twice as long, when they go by twice as fast or as slow as the song's"
                )
                Spacer()
                Button("Bar 1 Starts Here") { lane.startBar1(at: model.positionSeconds) }
                    .keyboardShortcut("b", modifiers: [.command, .control])
                    .help("Lines bar 1 up with the play position (on the nearest beat)")
                Button("Loop Bars…") { isLoopingBars = true }
            }
        }
    }

    /// The files the tab reads, and older Guitar Pro files, which can be
    /// chosen so their import says how to convert them.
    private static let types: [UTType] =
        (TabFile.extensions + ["gp5", "gp4", "gp3", "gpx"])
        .compactMap { UTType(filenameExtension: $0) } + [.xml]
}

/// The tab's bar playing now: a view of its own, as the play position it
/// reads moves about thirty times a second, so only these words are drawn
/// again as it does, not the panel and its pickers.
private struct TabBarNow: View {
    let model: PlayerModel
    let sync: TabSync

    var body: some View {
        if let bar = sync.bar(at: model.positionSeconds).map({ sync.bars[$0].number }) {
            Text("Bar \(bar)").monospacedDigit()
                .accessibilityLabel("Bar now")
                .accessibilityValue("\(bar)")
        }
    }
}

/// What to do when the tab's frets, as written, won't sound with the song
/// on the guitar as it's set: a capo, the key, or a retune.
private struct TabFitNote: View {
    let model: PlayerModel
    let tab: Tabs.Tab

    var body: some View {
        switch fit {
        // A bass part is read for its own sake, not played on the guitar.
        case .fits, .otherInstrument:
            EmptyView()
        case .off(let frets, let fitting, let key):
            // No capo for the run's Key while a step holds it.
            let capo = model.offersACapo ? fitting : nil
            HStack {
                Text(Self.sentence(frets: frets, capo: capo, key: key, yourCapo: model.yourCapo))
                Spacer()
                if let capo, !model.offersBesideKey(capo: capo) {
                    Button(PlayerModel.capoAction(capo)) {
                        model.yourCapo = capo
                    }
                }
                if let key {
                    Button(key == .none ? "Original Key" : "Key \(Self.move(key).capitalized)") {
                        model.keyShift = key
                    }
                }
            }
        case .otherTuning(let tuning):
            HStack {
                Text(
                    "This tab is for \(tuning?.name ?? "another tuning") and your guitar is in \(model.yourTuning.name): retune to play its frets as written."
                )
                Spacer()
                Button("Tuning and Capo…") { model.isShowingTuning = true }
            }
        }
    }

    private var fit: TabFit {
        TabFit(
            strings: tab.tuning,
            guitar: GuitarSetup(tuning: model.yourTuning, capo: model.yourCapo),
            shift: model.keyShift)
    }

    /// "up 2 frets", as the Key control says it.
    private static func move(_ key: KeyShift) -> String {
        HeardKey(recorded: nil, shift: key).move
    }

    /// "Played as written, the tab sounds 2 frets lower than the song: put
    /// a capo on fret 2, or go back to the original key."
    private static func sentence(frets: Int, capo: Int?, key: KeyShift?, yourCapo: Int) -> String {
        let count = abs(frets) == 1 ? "1 fret" : "\(abs(frets)) frets"
        let off =
            "Played as written, the tab sounds \(count) \(frets > 0 ? "higher" : "lower") than the song"
        let capoFix = capo.map { fret in
            switch (yourCapo, fret) {
            case (_, 0): "take your capo off"
            case (0, _): "put a capo on fret \(fret)"
            default: "move your capo to fret \(fret)"
            }
        }
        let keyFix = key.map {
            $0 == .none ? "go back to the original key" : "move Key \(move($0))"
        }
        let fixes = [capoFix, keyFix].compactMap(\.self)
        return fixes.isEmpty ? "\(off)." : "\(off): \(fixes.joined(separator: ", or "))."
    }
}

/// The staff: one line a string, highest on top, the bars in view with
/// their numbers and chords, frets on their strings, and the play position.
private struct TabStaff: View {
    let model: PlayerModel
    let tab: Tabs.Tab
    let sync: TabSync
    @State private var width: CGFloat = 0

    private static let gutter: CGFloat = 22
    private static let spacing: CGFloat = 16
    /// How far before its first beat a bar's line is drawn: clear of a
    /// note on that beat, which otherwise sits on the line and reads as
    /// the bar before's.
    private static let barLead: CGFloat = 10

    var body: some View {
        let window = Self.window(around: model.positionSeconds, length: model.durationSeconds)
        Canvas { context, size in
            draw(in: &context, size: size, window: window)
        }
        .frame(height: CGFloat(tab.tuning.count) * Self.spacing + 18 + chordRow)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
        .onTapGesture { point in
            guard width > Self.gutter, point.x > Self.gutter else { return }
            let fraction = (point.x - Self.gutter) / (width - Self.gutter)
            model.seek(
                toSeconds: window.lowerBound + (window.upperBound - window.lowerBound) * fraction)
        }
        // A plain element's value never reaches VoiceOver on the Mac, so
        // the label says what's drawn, as the fretboard's does.
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("Chart: Tab")
        .accessibilityLabel("Tab: \(summary(window))")
    }

    /// Eight seconds following the play position, a quarter of the way in.
    private static func window(around position: Double, length: Double) -> ClosedRange<Double> {
        let start = max(0, position - 2)
        return start...(start + 8)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, window: ClosedRange<Double>)
    {
        let strings = tab.tuning.count
        let span = window.upperBound - window.lowerBound
        func x(_ seconds: Double) -> CGFloat {
            Self.gutter + CGFloat((seconds - window.lowerBound) / span) * (size.width - Self.gutter)
        }
        func y(_ string: Int) -> CGFloat {
            CGFloat(strings - string) * Self.spacing + 4 + chordRow
        }
        func barX(_ seconds: Double) -> CGFloat { max(Self.gutter, x(seconds) - Self.barLead) }
        let playing = sync.bar(at: model.positionSeconds)
        for (index, bar) in sync.bars.enumerated()
        where bar.end > window.lowerBound && bar.start < window.upperBound {
            if index == playing {
                let rect = CGRect(
                    x: barX(bar.start), y: 0, width: barX(bar.end) - barX(bar.start),
                    height: size.height)
                context.fill(Path(rect), with: .color(.accentColor.opacity(0.1)))
            }
            let line = CGRect(
                x: barX(bar.start), y: y(strings - 1), width: 1, height: y(0) - y(strings - 1))
            context.fill(Path(line), with: .color(.secondary))
            // Above the staff at the bar line, where printed music numbers
            // a bar, clear of a note on the top string.
            context.draw(
                Text("\(bar.number)").font(.caption2).foregroundStyle(.secondary),
                at: CGPoint(x: barX(bar.start) + 2, y: y(strings - 1) - 7),
                anchor: .bottomLeading)
        }
        for string in 0..<strings {
            let line = CGRect(
                x: Self.gutter, y: y(string), width: size.width - Self.gutter, height: 0.5)
            context.fill(Path(line), with: .color(.secondary.opacity(0.6)))
            context.draw(
                Text(drawnName(string))
                    .font(.caption2).foregroundStyle(.secondary),
                at: CGPoint(x: 4, y: y(string)), anchor: .leading)
        }
        drawChords(in: &context, window: window, width: size.width, x: x, barX: barX)
        // Behind the notes, whose knockouts it passes under.
        let position = CGRect(x: x(model.positionSeconds), y: 0, width: 1, height: size.height)
        context.fill(Path(position), with: .color(.primary))
        drawNotes(in: &context, window: window, x: x, y: y)
    }

    /// The room over the strings for the song's chords, when it has some.
    private var chordRow: CGFloat {
        model.chordLane.timeline?.changes.isEmpty == false ? 16 : 0
    }

    /// The song's chords written over the bars, from its chord lane.
    private func chords(overBar index: Int) -> [BarChord] {
        model.chordLane.timeline.map {
            sync.chords(overBar: index, from: $0, tuning: tab.tuning)
        } ?? []
    }

    /// A chord as the tab's frets play it: the shape they make, the
    /// recorded chord less how far the tab's tuning sits from standard (E
    /// in a tab for E♭ standard); a Key shift moves the song, not the tab.
    private func name(of chord: Chord) -> String {
        let shapes = GuitarTuning.shapesOffset(ofStrings: tab.tuning) ?? 0
        let asRecorded = HeardKey(recorded: model.likelyKey, shift: .none)
        return asRecorded.behind(capo: shapes).name(of: chord)
    }

    /// Each bar's chords over it, at its line and at each change; one the
    /// bar picks out says to hold it, so a novice holds the shape rather
    /// than fretting note by note.
    private func drawChords(
        in context: inout GraphicsContext, window: ClosedRange<Double>, width: CGFloat,
        x: (Double) -> CGFloat, barX: (Double) -> CGFloat
    ) {
        for (index, bar) in sync.bars.enumerated()
        where bar.end > window.lowerBound && bar.start < window.upperBound {
            let chords = chords(overBar: index)
            for (offset, written) in chords.enumerated() {
                let left = written.start == bar.start ? barX(bar.start) + 3 : x(written.start)
                let right = min(
                    width,
                    chords.indices.contains(offset + 1)
                        ? x(chords[offset + 1].start) : barX(bar.end))
                let label = Self.label(
                    name(of: written.chord), isHeld: written.isHeld, room: right - left - 4,
                    in: context)
                context.draw(label, at: CGPoint(x: left, y: chordRow / 2 + 1), anchor: .leading)
            }
        }
    }

    /// The chord's name, then "hold the chord" for one the bar picks out,
    /// shortened to "hold" when that's all there's room for.
    private static func label(
        _ name: String, isHeld: Bool, room: CGFloat, in context: GraphicsContext
    ) -> GraphicsContext.ResolvedText {
        let wordings = isHeld ? ["  hold the chord", "  hold", ""] : [""]
        let labels = wordings.map { words in
            context.resolve(Text("\(Text(name).bold())\(words)").font(.caption))
        }
        let unbounded = CGSize(width: CGFloat.infinity, height: .infinity)
        return labels.first { $0.measure(in: unbounded).width <= room } ?? labels[labels.count - 1]
    }

    /// Each note's fret on its string, the ones sounding bold.
    private func drawNotes(
        in context: inout GraphicsContext, window: ClosedRange<Double>,
        x: (Double) -> CGFloat, y: (Int) -> CGFloat
    ) {
        for bar in sync.bars where bar.end > window.lowerBound && bar.start < window.upperBound {
            for note in bar.notes
            where note.start >= window.lowerBound && note.start < window.upperBound {
                let label = note.isTied ? "(\(note.fret))" : "\(note.fret)"
                let sounding =
                    note.start <= model.positionSeconds && model.positionSeconds < note.end
                let point = CGPoint(x: x(note.start), y: y(note.string))
                let text = context.resolve(
                    Text(label).font(.caption.monospacedDigit().weight(sounding ? .bold : .regular))
                        .foregroundStyle(
                            sounding
                                ? Color(nsColor: .alternateSelectedControlTextColor) : .primary))
                // Two points of room either side of the fret, so a tied
                // "(12)" sits inside its chip rather than spilling white
                // past it onto the staff.
                let width = max(14, text.measure(in: CGSize(width: 80, height: 14)).width + 4)
                let knockout = CGRect(
                    x: point.x - width / 2, y: point.y - 7, width: width, height: 14)
                // The note sounding is drawn as the Mac draws a selection,
                // never in the accent alone: the person picks it, and a
                // yellow one on the knockout's white reads at 1.5:1.
                context.fill(
                    Path(roundedRect: knockout, cornerRadius: 3),
                    with: .color(
                        Color(
                            nsColor: sounding
                                ? .selectedContentBackgroundColor : .textBackgroundColor)))
                context.draw(text, at: point)
            }
        }
    }

    /// A string's name as tab writes it beside its line: the top string
    /// in lowercase when a lower one shares its name, "e" above "E".
    private func drawnName(_ string: Int) -> String {
        let name = stringName(string)
        let isTop = string == tab.tuning.count - 1
        let sharesName = (0..<string).contains { stringName($0) == name }
        return isTop && sharesName ? name.lowercased() : name
    }

    /// A string's name from its tuning: "E", "B♭".
    private func stringName(_ string: Int) -> String {
        guard tab.tuning.indices.contains(string) else { return "" }
        // The name without its octave: "B♭2" is "B♭".
        return String(
            model.heardKey.recordedName(ofNote: tab.tuning[string]).prefix {
                !$0.isNumber && $0 != "-"
            })
    }

    /// The bars, chords and notes in view, for VoiceOver: "Bar 3, G, hold
    /// the chord: E string 3, D string 0…".
    private func summary(_ window: ClosedRange<Double>) -> String {
        let bars = sync.bars.indices.filter {
            sync.bars[$0].end > window.lowerBound && sync.bars[$0].start < window.upperBound
        }
        return bars.prefix(3).map { index in
            let bar = sync.bars[index]
            let notes = bar.notes.prefix(8).map { note in
                "\(stringName(note.string)) string \(note.fret)"
            }
            let chords: [String] = chords(overBar: index).map {
                $0.isHeld ? "\(name(of: $0.chord)), hold the chord" : name(of: $0.chord)
            }
            let heading =
                chords.isEmpty
                ? "Bar \(bar.number)" : "Bar \(bar.number), \(chords.joined(separator: " then "))"
            let played = notes.isEmpty ? "rest" : notes.joined(separator: ", ")
            return "\(heading): \(played)"
        }
        .joined(separator: "; ")
    }
}

/// Asks which bars to loop: from one bar number to another.
private struct LoopBarsSheet: View {
    let bars: Int
    let loop: (Int, Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var first = 1
    @State private var last = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Loop Bars").sheetTitleStyle()
            // Columns, as a Mac form lines its labels up: two rows of
            // their own each set their − and + by their label's length.
            Form {
                LabeledContent("From bar") {
                    PlusMinus(
                        "From bar", value: $first, in: 1...bars,
                        names: .init(fewer: "Earlier Start", more: "Later Start"),
                        text: "\(first)", minWidth: 28)
                }
                LabeledContent("To bar") {
                    PlusMinus(
                        "To bar", value: $last, in: first...bars,
                        names: .init(fewer: "Earlier End", more: "Later End"), text: "\(last)",
                        minWidth: 28)
                }
            }
            .formStyle(.columns)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Loop") {
                    loop(first, last)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 320)
        .onAppear { last = min(max(last, first), bars) }
        .onChange(of: first) { _, new in last = max(last, new) }
    }
}

/// A bar each of G, D, Em and C, as the preview's tab picks them out.
@MainActor
private var previewTabChords: ChordTimeline {
    ChordTimeline(
        changes: ["G", "D", "Em", "C"].enumerated().compactMap { bar, symbol in
            Chord(symbol: symbol).map {
                ChordTimeline.Change(time: PlayerModel.previewBeats[bar * 4], chord: $0)
            }
        })
}

#Preview("No tab yet") {
    TabPanel(model: .preview())
        .frame(width: 720)
        .padding()
}

#Preview("A tab and its chords, the play position in its first bar") {
    let model = PlayerModel.preview(withTabIn: "Tab")
        .keepingChords(previewTabChords)
    model.tabLane.beats = PlayerModel.previewBeats
    return TabPanel(model: model)
        .frame(width: 720)
        .padding()
        .showingProblems(of: model)
}

#Preview("A tab, Key moved up 2 frets") {
    let model = PlayerModel.preview(withTabIn: "Tab")
        .keepingChords(previewTabChords)
    model.tabLane.beats = PlayerModel.previewBeats
    model.keyShift = .up(2)
    return TabPanel(model: model)
        .frame(width: 720)
        .padding()
        .showingProblems(of: model)
}

#Preview("A tab whose file can't be read") {
    let model = PlayerModel.preview(withTabIn: "Tab, its file gone", keepingItsFile: false)
    return TabPanel(model: model)
        .frame(width: 720)
        .padding()
        .showingProblems(of: model)
}

#Preview("A tab just removed, Edit › Undo offered") {
    let model = PlayerModel.preview(withTabIn: "Tab, removed")
    // Where the file goes, not the Mac's Trash; the panel's Undo as
    // its view shows.
    model.tabLane.trash = { $0 }
    model.tabLane.undo.open(on: UndoManager())
    model.tabLane.remove()
    return TabPanel(model: model)
        .frame(width: 720)
        .padding()
        .showingProblems(of: model)
}

#Preview("A tab removed, the Trash wouldn't take its file") {
    let model = PlayerModel.preview(withTabIn: "Tab, set aside")
    model.tabLane.trash = { _ in throw CocoaError(.fileWriteNoPermission) }
    model.tabLane.undo.open(on: UndoManager())
    model.tabLane.remove()
    return TabPanel(model: model)
        .frame(width: 720)
        .padding()
        .showingProblems(of: model)
}

#Preview("Loop bars") {
    LoopBarsSheet(bars: 32) { _, _ in }
}
