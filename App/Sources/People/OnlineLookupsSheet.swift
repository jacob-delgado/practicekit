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
/// the first-use question and Settings › General.
struct OnlineLookupToggles: View {
    @Binding var choice: OnlineChoice

    var body: some View {
        Toggle(isOn: $choice.coverArt) {
            Text("Look up missing cover art")
            // Primary, not the gray a switch gives its description, which
            // fails the contrast audit at body size (App/CLAUDE.md).
            Text(
                "Asks Apple's iTunes Search (itunes.apple.com) for songs with no artwork, sending the song's artist and title."
            )
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("Look up missing cover art")
        Toggle(isOn: $choice.lyrics) {
            Text("Look up lyrics")
            Text(
                "Asks LRCLIB (lrclib.net), a free, open lyrics database, sending the song's title, artist, album and length."
            )
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("Look up lyrics")
    }
}

/// Settings › General's Online section: what the person practicing now
/// lets PracticeKit look up. Each person chooses their own.
struct OnlineLookupsSection: View {
    /// Who's practicing, shared with every window: Settings follows them.
    let people: PeopleModel

    var body: some View {
        if let current = people.current {
            Section {
                OnlineLookupToggles(
                    choice: Binding(
                        get: { people.currentLookups }, set: { people.setCurrentLookups($0) }))
            } header: {
                // Named when there is someone else, whose choice this isn't.
                Text(people.people.count > 1 ? "Online, for \(current.name)" : "Online")
            } footer: {
                Text(footer).foregroundStyle(.primary)
            }
        }
    }

    /// What is sent, and with more than one person, how to change another's.
    private var footer: String {
        let sent = "No name or account is sent, only the song's details."
        guard people.people.count > 1 else { return sent }
        return
            "Each person chooses their own: choose someone else in Who's Practicing to change theirs. \(sent)"
    }
}

/// Asked the first time each person uses PracticeKit: may it look things up
/// online for their songs? Both are off until they say yes.
struct OnlineLookupsSheet: View {
    let save: (OnlineChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var choice = OnlineChoice()
    /// Whether a switch was changed: once one was, the default button keeps
    /// what is set, even both off.
    @State private var isTouched = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Look Things Up Online?").font(.title2.bold())
            Text(
                "PracticeKit can fill in what your songs are missing by asking two free services. No name or account is sent, only the song's details."
            )
            .fixedSize(horizontal: false, vertical: true)
            Form {
                OnlineLookupToggles(choice: $choice)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            Text("You can change this any time in Settings › General.")
                .font(.callout)
            HStack {
                Spacer()
                // Named for what it keeps: "Not Now" promised asking
                // again, which it never does; Settings changes it.
                Button("Leave Both Off", role: .cancel) { finish(OnlineChoice()) }
                    .keyboardShortcut(.cancelAction)
                // Untouched, it turns both on, so Return answers yes, as the
                // keyboard-first rule asks; once a switch was changed, it
                // keeps what is set.
                Button(defaultTitle) {
                    finish(isTouched ? choice : OnlineChoice(coverArt: true, lyrics: true))
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .interactiveDismissDisabled()
        .onChange(of: choice) { isTouched = true }
    }

    /// The default button, named for what it does.
    private var defaultTitle: String {
        switch (isTouched, choice == OnlineChoice()) {
        case (false, _): "Turn On Both"
        case (true, true): "Done"
        case (true, false): "Turn On"
        }
    }

    /// Keeps the choice, so they aren't asked again, and closes.
    private func finish(_ choice: OnlineChoice) {
        save(choice)
        dismiss()
    }
}

/// Asks the person using the window about online lookups, the first time
/// each person is chosen. Every open window asks, as each switches to them;
/// answered in one, the question closes in the rest.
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
            .sheet(item: unanswered) { person in
                OnlineLookupsSheet { people.setLookups($0, for: person) }
            }
    }

    /// The person being asked, until they have answered here or in another
    /// window.
    private var unanswered: Binding<Person?> {
        Binding {
            asking.flatMap { people.lookups(for: $0) == nil ? $0 : nil }
        } set: {
            asking = $0
        }
    }
}

#Preview("First use") {
    OnlineLookupsSheet { _ in }
}

#Preview("In a profile, both on") {
    @Previewable @State var choice = OnlineChoice(coverArt: true, lyrics: true)
    Form {
        OnlineLookupToggles(choice: $choice)
    }
    .formStyle(.grouped)
    .frame(width: 460)
}
