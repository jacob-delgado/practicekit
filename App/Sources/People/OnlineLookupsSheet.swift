import Journal
import SwiftUI

extension EnvironmentValues {
    /// What the person practicing lets PracticeKit look up online.
    @Entry var onlineLookups = OnlineLookups()
}

/// The two switches, each saying where it looks and what it sends. Shared by
/// the first-use question and Settings › General.
struct OnlineLookupToggles: View {
    @Binding var choice: OnlineLookups

    var body: some View {
        Toggle(isOn: $choice.coverArt) {
            Text("Look up missing cover art")
            // Body size and primary, not the small gray a switch gives its
            // description, which fails the contrast audit (App/CLAUDE.md).
            Text(
                "Asks Apple's iTunes Search (itunes.apple.com) for songs with no artwork, sending the song's artist and title."
            )
            .font(.body)
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("Look up missing cover art")
        Toggle(isOn: $choice.lyrics) {
            Text("Look up lyrics")
            Text(
                "Asks LRCLIB (lrclib.net), a free, open lyrics database, sending the song's title, artist, album and length."
            )
            .font(.body)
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
    let save: (OnlineLookups) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var choice = OnlineLookups()
    /// Whether a switch was changed: once one was, the default button keeps
    /// what is set, even both off.
    @State private var isTouched = false

    var body: some View {
        // The grouped form's own margins are the sheet's: padded again, its
        // group sat twice as far in as the words above and below it.
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Look Things Up Online?").sheetTitleStyle()
                Text(
                    "PracticeKit can fill in what your songs are missing by asking two free services. No name or account is sent, only the song's details."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding([.horizontal, .top], 20)
            Form {
                OnlineLookupToggles(choice: $choice)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 16) {
                Text("You can change this any time in Settings › General.")
                    .font(.callout)
                buttons
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 460)
        .interactiveDismissDisabled()
        .onChange(of: choice) { isTouched = true }
    }

    private var buttons: some View {
        HStack {
            Spacer()
            // Named for what it keeps: "Not Now" promised asking
            // again, which it never does; Settings changes it.
            Button("Leave Both Off", role: .cancel) { finish(OnlineLookups()) }
                .keyboardShortcut(.cancelAction)
            // Untouched, it turns both on, so Return answers yes, as the
            // keyboard-first rule asks; once a switch was changed, it
            // keeps what is set.
            Button(defaultTitle) {
                finish(isTouched ? choice : OnlineLookups(coverArt: true, lyrics: true))
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    /// The default button, named for what it does.
    private var defaultTitle: String {
        switch (isTouched, choice == OnlineLookups()) {
        case (false, _): "Turn On Both"
        case (true, true): "Done"
        case (true, false): "Turn On"
        }
    }

    /// Keeps the choice, so they aren't asked again, and closes.
    private func finish(_ choice: OnlineLookups) {
        save(choice)
        dismiss()
    }
}

/// Asks the person using the window about online lookups, the first time
/// each person is chosen. Every open window asks, as each builds what it
/// keeps for them; answered in one, the question closes in the rest. It
/// comes with nothing done in the window, a person chosen in another, so
/// it waits until the window shows no sheet (``SheetInWindow``).
struct AsksAboutOnlineLookups: ViewModifier {
    let people: PeopleModel
    /// What the window keeps for the person practicing, built anew for
    /// each one chosen.
    let personal: PersonModels
    /// Whether the window shows a sheet, which the question waits for.
    let sheet: SheetInWindow
    /// Who this window is to ask, by ID, until they answer: asked only
    /// while they are the one practicing, so never once removed.
    @State private var asking: UUID?
    /// Who the question shows for: the one to ask, once the window showed
    /// no sheet.
    @State private var shown: UUID?
    /// Off in UI tests, which ask for it only when testing it.
    @AppStorage("asksAboutOnlineLookups", store: AppSettings.store) private var asks = true

    func body(content: Content) -> some View {
        content
            .task(id: personal.id) {
                guard asks, let person = personal.person, person.onlineLookups == nil
                else { return }
                asking = person.id
            }
            // Answered here or in another window: this one stops asking,
            // so a later change to who's here can't bring the question back.
            .onChange(of: hasAnswered) { _, answered in
                if answered { asking = nil }
            }
            .onChange(of: isDue, initial: true) { _, due in
                if due { shown = asking }
            }
            .sheet(item: unanswered) { person in
                OnlineLookupsSheet { people.setLookups($0, for: person) }
            }
    }

    /// Whether the person practicing has answered, here or in another window.
    private var hasAnswered: Bool {
        people.current?.onlineLookups != nil
    }

    /// Whether someone is to be asked, and the window shows nothing to
    /// wait for.
    private var isDue: Bool {
        asking != nil && shown == nil && !sheet.isShowing
    }

    /// The person the question shows for, while they are the one
    /// practicing and haven't answered. Put away, it is no longer shown;
    /// someone chosen since, still to ask, is asked next.
    private var unanswered: Binding<Person?> {
        Binding {
            guard let person = people.current, person.id == shown, !hasAnswered else {
                return nil
            }
            return person
        } set: { person in
            guard person == nil else { return }
            if asking == shown { asking = nil }
            shown = nil
        }
    }
}

#Preview("First use") {
    OnlineLookupsSheet { _ in }
}

#Preview("In a profile, both on") {
    @Previewable @State var choice = OnlineLookups(coverArt: true, lyrics: true)
    Form {
        OnlineLookupToggles(choice: $choice)
    }
    .formStyle(.grouped)
    .frame(width: 460)
}
