import AudioEngine
import Library
import SwiftUI
import Theory

/// Tuning and Capo: how the song was recorded, the person's capo, and the
/// two ways to play along: shift the song to standard tuning, or retune.
struct TuningSheet: View {
    @Bindable var model: PlayerModel
    let retune: (GuitarTuning) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Tuning and Capo").font(.title2.weight(.semibold))
            Form {
                Section("How the song was recorded") {
                    Picker("Tuning", selection: $model.songTuning.tuning) {
                        ForEach(GuitarTuning.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.radioGroup)
                    capoPicker("Band's capo", selection: $model.songTuning.recordedCapo)
                }
                Section("Your guitar") {
                    capoPicker("Your capo", selection: $model.yourCapo)
                    if let easiest = model.easiestCapo {
                        HStack {
                            Text(
                                easiest.fret == 0
                                    ? "Easiest as it is: \(easiest.shapes) shapes, no capo."
                                    : "Easiest: capo \(easiest.fret), \(easiest.shapes) shapes.")
                            Spacer()
                            if easiest.fret != model.yourCapo {
                                Button("Use Capo \(easiest.fret)") { model.yourCapo = easiest.fret }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            // Pinned under the scrolling choices, above Done: the ways to
            // play along are always in sight, however long the list of
            // tunings.
            Form {
                Section("Play along") {
                    standardRow
                    retuneRow
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
        // As tall as the window allows (`.page`), not the little the form
        // asks for: on a window of the default size the choices below the
        // list of tunings, the capo and how to play along, show at once,
        // and on a smaller window the form scrolls with Done in sight.
        .presentationSizing(.page)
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
                Text(
                    (model.standardShift == nil
                        ? "\(tuning.name) can't be matched by shifting the song. " : "")
                        + "Opens the tuner with the song's strings: "
                        + "\(tuning.stringNames.joined(separator: " "))."
                )
                .font(.callout)
            }
        }
    }

    /// A capo control like the Key control: minus, the fret, plus.
    private func capoPicker(_ title: String, selection: Binding<Int>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Button("Lower \(title)", systemImage: "minus") {
                    selection.wrappedValue = max(selection.wrappedValue - 1, 0)
                }
                .labelStyle(.evenIcon)
                .disabled(selection.wrappedValue == 0)
                // LabeledContent grays its value, which beside − and +
                // reads as disabled.
                Text(selection.wrappedValue == 0 ? "None" : "Fret \(selection.wrappedValue)")
                    .monospacedDigit().foregroundStyle(.primary).frame(minWidth: 56)
                    .accessibilityLabel(title)
                Button("Raise \(title)", systemImage: "plus") {
                    selection.wrappedValue = min(selection.wrappedValue + 1, 7)
                }
                .labelStyle(.evenIcon)
                .disabled(selection.wrappedValue == 7)
            }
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

#Preview("Your capo on fret 2") {
    let model = PlayerModel.preview()
    model.yourCapo = 2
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
