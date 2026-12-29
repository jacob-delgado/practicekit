import AudioEngine
import Journal
import Library
import Practice
import PracticeVocabulary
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
    /// The preferences of whoever practices, which General sets.
    let preferences: PreferencesModel
    let updates: AppUpdates
    // Kept: Settings opens on the pane last viewed, as the HIG asks, and
    // a button elsewhere can open it on the pane it names.
    @AppStorage(AppSettings.settingsPane, store: AppSettings.store) private var pane = Pane.general

    enum Pane: String { case general, library, people, pedals, advanced }

    var body: some View {
        TabView(selection: $pane) {
            Tab("General", systemImage: "gearshape", value: .general) {
                GeneralSettingsView(updates: updates, people: people, preferences: preferences)
                    .settingsPane()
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
                AdvancedSettingsView(people: people, preferences: preferences).settingsPane()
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

/// With someone else practicing here, that each person's settings are
/// their own, and where another's are changed: under a pane's own
/// section, which its header names.
struct EveryoneHasTheirOwnSettings: View {
    let people: PeopleModel

    var body: some View {
        if people.whoseSettings != nil {
            Text(
                "Everyone has their own settings. To change someone else's, choose them in File › Who's Practicing."
            )
            .foregroundStyle(.primary)
        }
    }
}

/// The person practicing's appearance, guitar input, step chime and
/// break reminder, and what they let PracticeKit look up online; and the
/// Mac's update checks.
struct GeneralSettingsView: View {
    @Bindable var updates: AppUpdates
    let people: PeopleModel
    let preferences: PreferencesModel
    /// The sound input chosen in System Settings, read again as it
    /// changes; a preview without one shows none.
    @Environment(MacInput.self) private var macInput: MacInput?

    /// The input the guitar is plugged into, what uses it, and where
    /// another device is chosen, in three lines at most: Stereo Pedal said
    /// to be for a stereo pedal, not a guitar and a microphone.
    private var guitarInputLine: String {
        guard let inputName = macInput?.reading.name else {
            return "No sound input is chosen in System Settings › Sound."
        }
        let usedBy =
            "The tuner, the amp and your takes use it. Choose another device in "
            + "System Settings › Sound."
        return macInput?.reading.offersAChoice == true
            ? "The input on \(inputName) your guitar is in, or Stereo Pedal for a stereo "
                + "pedal or modeler in both, not a guitar and a mic. \(usedBy)"
            : "\(inputName). \(usedBy)"
    }

    var body: some View {
        Form {
            Section {
                personsSettings
            } header: {
                // Named when there is someone else, whose settings these
                // aren't.
                if let whose = people.whoseSettings {
                    Text("For \(whose)").accessibilityAddTraits(.isHeader)
                }
            } footer: {
                // Said once for this section and Online's, both theirs.
                EveryoneHasTheirOwnSettings(people: people)
            }
            OnlineLookupsSection(people: people)
            // The Mac's, whoever practices: last, apart from theirs, and
            // said to be everyone's where the rest are someone's.
            if updates.isAvailable {
                Section {
                    Toggle("Check for updates automatically", isOn: $updates.automaticChecks)
                        .accessibilityLabel("Check for updates automatically")
                } header: {
                    if people.whoseSettings != nil {
                        Text("Updates, for everyone on this Mac").accessibilityAddTraits(.isHeader)
                    }
                }
            }
        }
    }

    /// The person practicing's own, each unavailable while no journal is
    /// open to keep it in.
    @ViewBuilder private var personsSettings: some View {
        Picker(
            "Appearance",
            selection: Binding(
                get: { preferences.appearance }, set: { preferences.set(\.appearance, to: $0) })
        ) {
            ForEach(Person.Preferences.Appearance.allCases, id: \.self) {
                Text($0.title).tag($0)
            }
        }
        .pickerStyle(.radioGroup)
        .disabled(!preferences.canChange)
        Toggle(
            "Open on the tuner",
            isOn: Binding(
                get: { preferences.opensOnTuner }, set: { preferences.set(\.opensOnTuner, to: $0) })
        )
        .accessibilityLabel("Open on the tuner")
        .disabled(!preferences.canChange)
        // One row, as a switch with its description: the input on the
        // right edge with the other controls, and on the left what it's
        // an input of, where "Input 1" alone didn't say. A device with
        // one input has nothing to choose. Named for the guitar, not
        // for recording: a tuner that hears nothing sends a person
        // looking for their guitar's input.
        LabeledContent {
            if macInput?.reading.offersAChoice == true {
                Picker(
                    "Guitar input",
                    selection: Binding(
                        get: { preferences.guitarInput },
                        set: { preferences.set(\.guitarInput, to: $0) })
                ) { GuitarInputChoices() }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help(GuitarInputPicker.help)
                .disabled(!preferences.canChange)
            }
        } label: {
            Text("Guitar input")
            // A label's second line is drawn small and gray, which
            // fails the contrast audit (App/CLAUDE.md).
            Text(guitarInputLine).font(.body).foregroundStyle(.primary)
        }
        Toggle(
            "Chime when a step's time is up",
            isOn: Binding(
                get: { preferences.playsStepChime },
                set: { preferences.set(\.playsStepChime, to: $0) })
        )
        .accessibilityLabel("Chime when a step's time is up")
        .disabled(!preferences.canChange)
        Toggle(
            isOn: Binding(
                get: { preferences.plansBreaks }, set: { preferences.set(\.plansBreaks, to: $0) })
        ) {
            Text("Plan a break in long sessions")
            // As SessionPlan.suggest places breaks, by the person's rules.
            let rules = PracticeRules()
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
        .disabled(!preferences.canChange)
    }
}

/// The Settings window on General, its settings Sam's, kept in a journal
/// in memory: a click in a live preview changes no one's.
@MainActor
private func settingsPreview() -> some View {
    UserDefaults.previews.removeObject(forKey: AppSettings.settingsPane)
    let library = PreviewLibrary.practiced()
    return SettingsView(
        storage: .preview(songs: PreviewLibrary.songs),
        people: PeopleModel(
            journal: library.journal, removedTakes: PreviewLibrary.removedTakes,
            problems: library.problems, defaults: .previews),
        trash: .preview, problems: library.problems, pedals: PedalsModel.preview(ControllerMap()),
        preferences: .preview(library), updates: AppUpdates(enabled: false)
    )
    .environment(MacInput.theMacsMicrophone)
}

#Preview("General") {
    settingsPreview()
}

#Preview("General, dark") {
    settingsPreview()
        .preferredColorScheme(.dark)
}

#Preview("General, two people, a two-input interface, its input to choose") {
    let library = PreviewLibrary.practiced()
    return GeneralSettingsView(
        updates: AppUpdates(enabled: false),
        people: .preview(library, adding: ["Ana"]),
        preferences: .preview(library) { $0.guitarInput = .stereoPair }
    )
    .formStyle(.grouped)
    .frame(width: 560, height: 560)
    .environment(MacInput.aTwoInputInterface)
}

#if DEBUG
    #Preview("General, two people, in a build that updates itself") {
        let library = PreviewLibrary.practiced()
        return GeneralSettingsView(
            updates: .preview(),
            people: .preview(library, adding: ["Ana"]),
            preferences: .preview(library)
        )
        .formStyle(.grouped)
        .frame(width: 560, height: 900)
        .environment(MacInput.theMacsMicrophone)
    }
#endif
