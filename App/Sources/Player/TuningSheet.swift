import AudioEngine
import Library
import PracticeVocabulary
import SwiftUI
import Theory

/// Tuning and Capo: how the song was recorded, the person's capo, and the
/// two ways to play along: shift the song to standard tuning, or retune.
struct TuningSheet: View {
    @Bindable var model: PlayerModel
    let retune: (GuitarTuning) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showsRecording = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Tuning and Capo").sheetTitleStyle()
                .padding(.horizontal, TempoSheet.formInset)
            // What the person does first, then how to play along; how the
            // song was recorded, which a novice rarely knows, folded below.
            Form {
                Section("Your guitar") {
                    capoPicker("Your capo", selection: $model.yourCapo)
                    if let easiest = model.easiestCapo {
                        HStack {
                            Text(
                                easiest.fret == 0
                                    ? "Easiest as it is: \(easiest.shapes) shapes, no capo."
                                    : "Easiest: capo \(easiest.fret), \(easiest.shapes) shapes.")
                            Spacer()
                            if let easier = model.easierCapo {
                                Button(PlayerModel.capoAction(easier.fret)) {
                                    model.yourCapo = easier.fret
                                }
                            }
                        }
                    }
                }
                Section("Play along") {
                    if let advice = model.ownShapesAdvice { Text(advice) }
                    standardRow
                    retuneRow
                }
                // A button, not a disclosure group: in a grouped form the
                // group's triangle has no action the accessibility audit
                // finds, and clicking its words doesn't open it.
                Section {
                    LabeledContent("How the song was recorded: \(recording)") {
                        Button(showsRecording ? "Hide" : "Change") { showsRecording.toggle() }
                            .accessibilityLabel(
                                showsRecording
                                    ? "Hide how the song was recorded"
                                    : "Change how the song was recorded")
                    }
                    if showsRecording {
                        Picker("Tuning", selection: $model.songTuning.tuning) {
                            ForEach(GuitarTuning.allCases, id: \.self) { Text($0.name).tag($0) }
                        }
                        .pickerStyle(.radioGroup)
                        capoPicker("Band's capo", selection: $model.songTuning.recordedCapo)
                        // Under the choices it eases: folded, it read as
                        // about the person's own guitar.
                        Text("Not sure? Standard is right for most songs.")
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, TempoSheet.formInset)
        }
        .padding(20)
        .frame(width: 480)
        // Escape closes it, as Done does: it changes as it goes, with
        // nothing to cancel.
        .onExitCommand { dismiss() }
        // As tall as the window allows (`.page`), not the little the form
        // asks for: on a window of the default size the choices below the
        // list of tunings, the capo and how to play along, show at once,
        // and on a smaller window the form scrolls with Done in sight.
        .presentationSizing(.page)
    }

    /// "Drop D, band's capo on fret 2": the recording's tuning and capo,
    /// standard said as a tuning ("Standard tuning"), as the others read.
    private var recording: String {
        let tuning = model.songTuning.tuning
        let capo = model.songTuning.recordedCapo
        return (tuning == .standard ? "Standard tuning" : tuning.name)
            + (capo == 0 ? "" : ", band's capo on fret \(capo)")
    }

    /// Shifting the song to standard tuning, when a shift can match it:
    /// the button, then why.
    @ViewBuilder private var standardRow: some View {
        if let shift = model.standardShift {
            VStack(alignment: .leading, spacing: 4) {
                Button(Self.shiftTitle(shift)) { model.playInStandardTuning() }
                Text(
                    model.songTuning.standardShiftReason(capo: model.yourCapo).map {
                        "\($0) Shifting the song lets the band's shapes work on your guitar as it is."
                    } ?? "Your guitar already matches the recording."
                )
                .font(.callout)
            }
        }
    }

    /// "Shift the Song Up 2 Frets", or "Play As Recorded" when no shift is
    /// needed.
    private static func shiftTitle(_ shift: KeyShift) -> String {
        guard shift != .none else { return "Play As Recorded" }
        let count = abs(shift.semitones)
        let frets = count == 1 ? "1 Fret" : "\(count) Frets"
        return "Shift the Song \(shift > .none ? "Up" : "Down") \(frets)"
    }

    /// Retuning to the song's tuning, when it isn't standard: the button,
    /// then the strings it tunes to, and why it's the only way when a
    /// shift can't match the song.
    @ViewBuilder private var retuneRow: some View {
        let tuning = model.songTuning.tuning
        if tuning != .standard {
            VStack(alignment: .leading, spacing: 4) {
                Button("Retune to \(tuning.name)…") {
                    model.playRetuned()
                    retune(tuning)
                }
                Text(retuneWords(to: tuning))
                    .font(.callout)
            }
        }
    }

    /// "To play along, tune your low E string down to D (2 frets lower).
    /// Shifting the song can't match Drop D. The tuner opens with its
    /// strings: D A D G B E."
    private func retuneWords(to tuning: GuitarTuning) -> String {
        let how = tuning.retuning(from: model.yourTuning).map { "To play along, \($0). " } ?? ""
        let shift =
            tuning.offsetFromStandard == nil ? "Shifting the song can't match \(tuning.name). " : ""
        return how + shift
            + "The tuner opens with its strings: \(tuning.stringNames.joined(separator: " "))."
    }

    /// A capo control like the Key control: minus, the fret, plus.
    private func capoPicker(_ title: String, selection: Binding<Int>) -> some View {
        LabeledContent(title) {
            PlusMinus(
                title, value: selection, in: GuitarSetup.capoFrets,
                names: .init(fewer: "Lower \(title)", more: "Raise \(title)"),
                text: selection.wrappedValue == 0 ? "None" : "Fret \(selection.wrappedValue)",
                minWidth: 56)
        }
    }
}

/// Opens the Tuning and Capo sheet when the player asks.
struct TuningSheetPresenter: ViewModifier {
    @Bindable var model: PlayerModel
    @Environment(TunerModel.self) private var tuner: TunerModel?
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.sheet(isPresented: $model.isShowingTuning) {
            TuningSheet(model: model) { tuning in
                tuner?.tuning = tuning
                model.isShowingTuning = false
                openWindow(id: "tuner")
            }
        }
    }
}

// At the height `.page` gives the sheet on a window of the default size,
// 1200 by 800.
#Preview("Standard tuning") {
    TuningSheet(model: .preview()) { _ in }
        .frame(height: 708)
}

#Preview("Your capo on fret 2, a song in A") {
    let model = PlayerModel.preview()
    model.likelyKey = ModalScale(home: PitchClass(9), mode: .ionian)
    model.yourCapo = 2
    return TuningSheet(model: model) { _ in }
        .frame(height: 708)
}

#Preview("Your capo on fret 12, as high as a capo goes") {
    let model = PlayerModel.preview()
    model.yourCapo = GuitarSetup.capoFrets.upperBound
    return TuningSheet(model: model) { _ in }
        .frame(height: 708)
}

#Preview("Drop D: retune to play along") {
    let model = PlayerModel.preview(withFilesIn: "Drop D")
    model.songTuning = SongTuning(tuning: .dropD)
    return TuningSheet(model: model) { _ in }
        .frame(height: 708)
        .showingProblems(of: model)
}
