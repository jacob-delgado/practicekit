import AudioEngine
import Controllers
import Library
import Practice
import SwiftUI

/// The Settings window (⌘,), one tab per kind of setting (HIG: "Settings").
struct SettingsView: View {
    let storage: StorageModel
    /// Who's practicing: the library's, shared with every window.
    let people: PeopleModel
    /// Where a song moved to the Trash from the Library pane is noted.
    let trash: SongTrash
    let problems: LibraryProblems
    let pedals: PedalsModel
    let updates: AppUpdates
    // Kept: Settings opens on the pane last viewed, as the HIG asks, and
    // a button elsewhere can open it on the pane it names.
    @AppStorage(AppSettings.settingsPane, store: AppSettings.store) private var pane = Pane.general

    enum Pane: String { case general, library, people, pedals, advanced }

    var body: some View {
        TabView(selection: $pane) {
            Tab("General", systemImage: "gearshape", value: .general) {
                GeneralSettingsView(updates: updates, people: people).settingsPane()
            }
            Tab("Library", systemImage: "externaldrive", value: .library) {
                StorageSettingsView(
                    model: storage, trash: trash, people: { [people] in people.takeOwners }
                )
                .settingsPane()
            }
            Tab("People", systemImage: "person.2", value: .people) {
                PeopleSettingsView(model: people, problems: problems).settingsPane()
            }
            Tab("Pedals", systemImage: "pedal.accelerator", value: .pedals) {
                PedalsSettingsView(model: pedals).settingsPane()
            }
            Tab("Advanced", systemImage: "gearshape.2", value: .advanced) {
                AdvancedSettingsView().settingsPane()
            }
        }
    }
}

extension View {
    /// One size for every Settings tab, as System Settings keeps one size
    /// whichever pane is showing: the window doesn't jump between tabs, and
    /// a pane with more in it scrolls.
    func settingsPane() -> some View {
        formStyle(.grouped).frame(width: 560, height: 560)
    }
}

/// Appearance, the step chime and the break reminder, and what the person
/// practicing lets PracticeKit look up online.
struct GeneralSettingsView: View {
    @Bindable var updates: AppUpdates
    let people: PeopleModel
    @AppStorage(AppSettings.appearance, store: AppSettings.store) private var appearance =
        Appearance.system
    @AppStorage(AppSettings.stepChime, store: AppSettings.store) private var playsStepChime = true
    @AppStorage(AppSettings.breakReminder, store: AppSettings.store) private var plansBreaks = true
    @AppStorage(AppSettings.opensOnTuner, store: AppSettings.store) private var opensOnTuner = true
    @AppStorage(AppSettings.guitarInput, store: AppSettings.store) private var guitarInput =
        InputChannel.first
    /// The sound input chosen in System Settings, its name and how many
    /// inputs it has, read as the pane opens: from the Mac, or a preview's.
    var readInput: @MainActor () -> (name: String?, count: Int?) = {
        (LiveInput.chosenName, GuitarInputPicker.countInputs())
    }
    @State private var inputName: String?
    @State private var inputCount: Int?

    /// The input the guitar is plugged into, what hears it, and where
    /// another device is chosen.
    private var guitarInputLine: String {
        guard let inputName else { return "No sound input is chosen in System Settings › Sound." }
        let heardBy =
            "The tuner, the amp with its meter and looper, and your takes hear it. "
            + "Choose another device in System Settings › Sound."
        return (inputCount ?? 0) > 1
            ? "The input on \(inputName) your guitar is plugged into, or Stereo 1 & 2 for a "
                + "stereo pedal in both. \(heardBy)"
            : "\(inputName). \(heardBy)"
    }

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                ForEach(Appearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .onChange(of: appearance) { _, new in new.apply() }
            Toggle("Open on the tuner", isOn: $opensOnTuner)
                .accessibilityLabel("Open on the tuner")
            if updates.isAvailable {
                Toggle("Check for updates automatically", isOn: $updates.automaticChecks)
                    .accessibilityLabel("Check for updates automatically")
            }
            // One row, as a switch with its description: the input on the
            // right edge with the other controls, and on the left what it's
            // an input of, where "Input 1" alone didn't say. A device with
            // one input has nothing to choose. Named for the guitar, not
            // for recording: a tuner that hears nothing sends a person
            // looking for their guitar's input.
            LabeledContent {
                if (inputCount ?? 0) > 1 {
                    Picker("Guitar input", selection: $guitarInput) { GuitarInputChoices() }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                        .help(
                            "The input on \(inputName ?? "your device") your guitar is plugged into"
                        )
                }
            } label: {
                Text("Guitar input")
                // A label's second line is drawn small and gray, which
                // fails the contrast audit (App/CLAUDE.md).
                Text(guitarInputLine).font(.body).foregroundStyle(.primary)
            }
            .task { (inputName, inputCount) = readInput() }
            Toggle("Chime when a step's time is up", isOn: $playsStepChime)
                .accessibilityLabel("Chime when a step's time is up")
            Toggle(isOn: $plansBreaks) {
                Text("Plan a break in long sessions")
                // As SessionPlan.suggest places breaks, by the person's rules.
                let rules = AppSettings.rules
                // Body size and primary, not the small gray a switch gives
                // its description, which fails the contrast audit.
                Text(
                    "Sessions over \(rules.longSessionMinutes) minutes are split into even stretches of up to \(rules.longestStretchMinutes) minutes, with \(rules.breakMinutes) minutes off the guitar between them."
                )
                .font(.body)
                .foregroundStyle(.primary)
            }
            // A grouped form's switch shows its name beside it, not on it:
            // name each one, so VoiceOver and tests find it by name.
            .accessibilityLabel("Plan a break in long sessions")
            OnlineLookupsSection(people: people)
        }
    }
}

/// The Settings window on General, with the previews' settings at their
/// defaults rather than the app's: a click in a live preview changes
/// neither the person's appearance nor their chime.
@MainActor
private func settingsPreview() -> some View {
    let shown = [
        AppSettings.settingsPane, AppSettings.appearance, AppSettings.stepChime,
        AppSettings.breakReminder, AppSettings.opensOnTuner, AppSettings.guitarInput,
    ]
    shown.forEach(UserDefaults.previews.removeObject(forKey:))
    let library = PreviewLibrary.practiced()
    return SettingsView(
        storage: .preview(songs: PreviewLibrary.songs),
        people: PeopleModel(
            journal: library.journal, removedTakes: PreviewLibrary.removedTakes,
            problems: library.problems, defaults: .previews),
        trash: .preview, problems: library.problems, pedals: PedalsModel.preview(ControllerMap()),
        updates: AppUpdates(enabled: false)
    )
}

#Preview("General") {
    settingsPreview()
}

#Preview("General, dark") {
    settingsPreview()
        .preferredColorScheme(.dark)
}

#Preview("General, a two-input interface, its input to choose") {
    UserDefaults.previews.removeObject(forKey: AppSettings.guitarInput)
    let library = PreviewLibrary.practiced()
    return GeneralSettingsView(
        updates: AppUpdates(enabled: false),
        people: PeopleModel(
            journal: library.journal, removedTakes: PreviewLibrary.removedTakes,
            problems: library.problems, defaults: .previews),
        readInput: { ("USB Audio Interface", 2) }
    )
    .formStyle(.grouped)
    .frame(width: 560, height: 560)
}
