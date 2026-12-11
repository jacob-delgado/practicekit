import AudioEngine
import Controllers
import Journal
import Library
import Practice
import SwiftUI

/// The Settings window (⌘,), one tab per kind of setting (HIG: "Settings").
struct SettingsView: View {
    let storage: StorageModel
    let journal: Journal?
    let problems: LibraryProblems
    let pedals: PedalsModel
    let updates: AppUpdates
    /// Where the General and People panes read and keep who is
    /// practicing: the app's settings, or a preview's own.
    var peopleDefaults: UserDefaults = .standard
    // Kept: Settings opens on the pane last viewed, as the HIG asks, and
    // a button elsewhere can open it on the pane it names.
    @AppStorage(AppSettings.settingsPane, store: AppSettings.store) private var pane = Pane.general

    enum Pane: String { case general, library, people, pedals, advanced }

    var body: some View {
        TabView(selection: $pane) {
            Tab("General", systemImage: "gearshape", value: .general) {
                GeneralSettingsView(
                    updates: updates, journal: journal, problems: problems,
                    peopleDefaults: peopleDefaults
                )
                .settingsPane()
            }
            Tab("Library", systemImage: "externaldrive", value: .library) {
                StorageSettingsView(model: storage).settingsPane()
            }
            Tab("People", systemImage: "person.2", value: .people) {
                PeopleSettingsView(
                    journal: journal, problems: problems, showLibrary: { pane = .library },
                    defaults: peopleDefaults
                )
                .settingsPane()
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
    let journal: Journal?
    let problems: LibraryProblems
    /// Where who is practicing is kept, as the People pane keeps it.
    var peopleDefaults: UserDefaults = .standard
    /// Made once the pane shows, as the People pane makes its own.
    @State private var people: PeopleModel?
    @AppStorage(AppSettings.appearance) private var appearance = Appearance.system
    @AppStorage(AppSettings.stepChime) private var playsStepChime = true
    @AppStorage(AppSettings.breakReminder) private var plansBreaks = true
    @AppStorage(AppSettings.opensOnTuner, store: AppSettings.store) private var opensOnTuner = true
    @AppStorage(AppSettings.recordingInput) private var recordingInput = 0
    /// The sound input chosen in System Settings, read as the pane opens.
    @State private var inputName: String?
    @State private var inputCount: Int?

    /// Where takes are recorded from, and where that is chosen.
    private var recordingFrom: String {
        guard let inputName else { return "No sound input is chosen in System Settings › Sound." }
        return (inputCount ?? 0) > 1
            ? "The input on \(inputName) your guitar is plugged into. Choose another device in "
                + "System Settings › Sound."
            : "\(inputName). Choose another device in System Settings › Sound."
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
            // one input has nothing to choose.
            LabeledContent {
                if (inputCount ?? 0) > 1 {
                    Picker("Record from", selection: $recordingInput) {
                        Text("Input 1").tag(0)
                        Text("Input 2").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help(
                        "The input on \(inputName ?? "your interface") your guitar is plugged into")
                }
            } label: {
                Text("Record from")
                Text(recordingFrom).foregroundStyle(.primary)
            }
            .task {
                inputName = LiveInput.chosenName
                inputCount = LiveInput.chosenInputCount
            }
            Toggle("Chime when a step's time is up", isOn: $playsStepChime)
                .accessibilityLabel("Chime when a step's time is up")
            Toggle(isOn: $plansBreaks) {
                Text("Plan a break in long sessions")
                // As SessionPlan.suggest places breaks, by the person's rules.
                let rules = AppSettings.rules
                // Primary, not the gray a switch gives its description,
                // which fails the contrast audit at body size.
                Text(
                    "Sessions over \(rules.longSessionMinutes) minutes are split into even stretches of up to \(rules.longestStretchMinutes) minutes, with \(rules.breakMinutes) minutes off the guitar between them."
                )
                .foregroundStyle(.primary)
            }
            // A grouped form's switch shows its name beside it, not on it:
            // name each one, so VoiceOver and tests find it by name.
            .accessibilityLabel("Plan a break in long sessions")
            if let people { OnlineLookupsSection(people: people) }
        }
        .task {
            if people == nil {
                people = PeopleModel(journal: journal, problems: problems, defaults: peopleDefaults)
            }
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
        AppSettings.breakReminder, AppSettings.opensOnTuner, AppSettings.recordingInput,
    ]
    shown.forEach(UserDefaults.previews.removeObject(forKey:))
    let library = PreviewLibrary.practiced()
    return SettingsView(
        storage: .preview(songs: PreviewLibrary.songs), journal: library.journal,
        problems: library.problems, pedals: PedalsModel.preview(ControllerMap()),
        updates: AppUpdates(enabled: false), peopleDefaults: .previews
    )
    .defaultAppStorage(.previews)
}

#Preview("General") {
    settingsPreview()
}

#Preview("General, dark") {
    settingsPreview()
        .preferredColorScheme(.dark)
}
