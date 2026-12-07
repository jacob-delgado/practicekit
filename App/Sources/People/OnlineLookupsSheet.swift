import Journal
import SwiftUI

/// What a person lets PracticeKit look up online for their songs.
struct OnlineChoice: Equatable {
    var coverArt = false
    var lyrics = false
}

extension EnvironmentValues {
    /// What the person practicing lets PracticeKit look up online.
    @Entry var onlineLookups = OnlineChoice()
}

/// The two switches, each saying where it looks and what it sends. Shared by
/// the first-use question and the person's profile.
struct OnlineLookupToggles: View {
    @Binding var choice: OnlineChoice

    var body: some View {
        Toggle(isOn: $choice.coverArt) {
            Text("Look up missing cover art")
            Text(
                "Asks Apple's iTunes Search (itunes.apple.com) for songs with no artwork, sending the song's artist and title."
            )
        }
        .accessibilityLabel("Look up missing cover art")
        Toggle(isOn: $choice.lyrics) {
            Text("Look up lyrics")
            Text(
                "Asks LRCLIB (lrclib.net), a free, open lyrics database, sending the song's title, artist, album and length."
            )
        }
        .accessibilityLabel("Look up lyrics")
    }
}

/// Asked the first time each person uses PracticeKit: may it look things up
/// online for their songs? Both are off until they say yes.
struct OnlineLookupsSheet: View {
    let name: String
    let save: (OnlineChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var choice = OnlineChoice()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Look Things Up Online?").font(.title2.bold())
            Text(
                "\(name), PracticeKit can fill in what your songs are missing by asking two free services. Nothing about you is sent, only about the song."
            )
            .fixedSize(horizontal: false, vertical: true)
            Form {
                OnlineLookupToggles(choice: $choice)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            Text("You can change this any time in Settings › People.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Not Now", role: .cancel) { finish(OnlineChoice()) }
                    .keyboardShortcut(.cancelAction)
                Button("Done") { finish(choice) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .interactiveDismissDisabled()
    }

    /// Keeps the choice, so they aren't asked again, and closes.
    private func finish(_ choice: OnlineChoice) {
        save(choice)
        dismiss()
    }
}

/// Asks the person using the window about online lookups, the first time
/// each person is chosen.
struct AsksAboutOnlineLookups: ViewModifier {
    let people: PeopleModel
    @State private var asking: Person?
    /// Off in UI tests, which ask for it only when testing it.
    @AppStorage("asksAboutOnlineLookups") private var asks = true

    func body(content: Content) -> some View {
        content
            .task(id: people.current?.id) {
                guard asks, let person = people.current, people.lookups(for: person) == nil
                else { return }
                asking = person
            }
            .sheet(item: $asking) { person in
                OnlineLookupsSheet(name: person.name) { people.setLookups($0, for: person) }
            }
    }
}

#Preview("First use") {
    OnlineLookupsSheet(name: "Sam") { _ in }
}

#Preview("First use, a long name") {
    OnlineLookupsSheet(name: "Alexandra Montgomery-Rivera") { _ in }
}

#Preview("In a profile, both on") {
    @Previewable @State var choice = OnlineChoice(coverArt: true, lyrics: true)
    Form {
        OnlineLookupToggles(choice: $choice)
    }
    .formStyle(.grouped)
    .frame(width: 460)
}
