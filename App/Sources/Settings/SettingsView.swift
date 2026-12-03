import SwiftUI

/// The Settings window (⌘,), one tab per kind of setting (HIG: "Settings").
struct SettingsView: View {
    let open: OpenLibrary
    let pedals: PedalsModel
    let updates: AppUpdates

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettingsView(updates: updates)
            }
            Tab("Library", systemImage: "externaldrive") {
                StorageSettingsView(location: open.location)
            }
            Tab("People", systemImage: "person.2") {
                PeopleSettingsView(journal: open.journal)
            }
            Tab("Pedals", systemImage: "pedal.accelerator") {
                PedalsSettingsView(model: pedals)
            }
        }
        .scenePadding()
    }
}

/// Appearance, the step chime and the break reminder.
struct GeneralSettingsView: View {
    @Bindable var updates: AppUpdates
    @AppStorage(AppSettings.appearance) private var appearance = Appearance.system
    @AppStorage(AppSettings.stepChime) private var playsStepChime = true
    @AppStorage(AppSettings.breakReminder) private var plansBreaks = true
    @AppStorage(AppSettings.opensOnTuner) private var opensOnTuner = true
    @AppStorage(AppSettings.recordingInput) private var recordingInput = 0

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                ForEach(Appearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .onChange(of: appearance) { _, new in new.apply() }
            Toggle("Open on the tuner", isOn: $opensOnTuner)
            if updates.isAvailable {
                Toggle("Check for updates automatically", isOn: $updates.automaticChecks)
            }
            Picker("Record from", selection: $recordingInput) {
                Text("Input 1").tag(0)
                Text("Input 2").tag(1)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .help(
                "The input your guitar is plugged into, on the sound input chosen in System Settings"
            )
            Toggle("Chime when a step's time is up", isOn: $playsStepChime)
            Toggle(isOn: $plansBreaks) {
                Text("Plan a break in long sessions")
                Text(
                    "Sessions over 30 minutes take five minutes off the guitar after the first fifteen."
                )
            }
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
