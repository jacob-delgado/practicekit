import Coaching
import Practice
import PracticeVocabulary
import SwiftUI

/// What a long day's step on the part missed most works on, with the
/// part's loop, from a bar before it so the person comes in on time, and
/// Choose Part to work on another. Nothing while the step's song can't
/// play: a part is worked on in runs, and Clean and Miss take none
/// (`SessionModel.asksForRuns`).
struct PartMissedMostLine: View {
    @FocusedValue(\.player) private var player
    let model: SessionModel

    var body: some View {
        if model.asksForRuns { partAndWaysOn }
    }

    @ViewBuilder private var partAndWaysOn: some View {
        if let line = model.partFoundLine {
            Text(line).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                // Found as the journal is read, after the step showed: said
                // to VoiceOver, which hears nothing else change; as what the
                // step found changes only, not as the cold run marked moves
                // the line on, which would cut off what marking it says,
                // nor again on coming back to the step, where VoiceOver
                // reads it as it reads the rest.
                .onChange(of: model.partFound) {
                    guard let found = model.partFoundLine else { return }
                    AccessibilityNotification.Announcement(found).post()
                }
        }
        // On one line where they fit, so the coach's lines stay up the
        // column; nothing at all on a step with neither, so it adds no gap.
        if (player != nil && model.partWorkedOn != nil) || model.offersChoosePart {
            ViewThatFits(in: .horizontal) {
                HStack { buttons }
                VStack(alignment: .leading) { buttons }
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        if let player, let part = model.partWorkedOn {
            LoopPart(player: player, part: part) { model.forgetPlayed(on: $0) }
        }
        if model.offersChoosePart {
            Button("Choose Part…") { model.openChoosePart() }
                .disabled(!model.canChoosePart)
                .help(
                    "Work on another part of the song, or on all of it, for the rest of this step")
        }
    }
}

/// Choose Part: the part of the song to work on for the rest of the step,
/// or the whole song.
struct ChoosePartSheet: View {
    /// The song's parts, in its order.
    let parts: [SongFocus.Part]
    /// Today's misses in each, by its identity.
    let misses: [SectionID: Int]
    /// Choose: the part chosen, or nil for the whole song.
    let chose: (SongFocus.Part?) -> Void
    let cancel: () -> Void
    /// The part chosen; nil for the whole song.
    @State private var choice: SectionID?

    init(
        parts: [SongFocus.Part], misses: [SectionID: Int], current: SongFocus.Part?,
        chose: @escaping (SongFocus.Part?) -> Void, cancel: @escaping () -> Void
    ) {
        self.parts = parts
        self.misses = misses
        self.chose = chose
        self.cancel = cancel
        _choice = State(initialValue: current?.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Part").sheetTitleStyle()
            Text("What would you like to work on for the rest of this step?")
                .fixedSize(horizontal: false, vertical: true)
            Picker("Part", selection: $choice) {
                Text("The whole song").tag(SectionID?.none)
                ForEach(parts, id: \.id) { Text(row(for: $0)).tag(Optional($0.id)) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Choose") { chose(parts.first { $0.id == choice }) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    /// `part`'s radio button: its name and where it starts, as the
    /// waveform shows it, and today's misses in it, so the choice is an
    /// informed one: "Chorus 2 (1:52): 1 miss today".
    private func row(for part: SongFocus.Part) -> String {
        let named = "\(part.name) (\(WaveformView.clock(part.seconds.lowerBound)))"
        return switch misses[part.id, default: 0] {
        case 0: named
        case 1: "\(named): 1 miss today"
        case let count: "\(named): \(count) misses today"
        }
    }
}

#if DEBUG
    /// A song's parts, in place of a player's.
    @MainActor private let previewSongParts = PreviewStepPlayer(parts: [
        SongFocus.Part(id: .intro, name: "Intro", seconds: 0...10),
        SongFocus.Part(id: .verse, name: "Verse", seconds: 10...40),
        SongFocus.Part(id: .chorus1, name: "Chorus", seconds: 40...65),
        SongFocus.Part(id: .bridge, name: "Bridge", seconds: 95...120),
        SongFocus.Part(id: .chorus2, name: "Chorus", seconds: 120...150),
    ])

    /// The coach on the middle step of 61 minutes, on the part missed
    /// most, the day's cold run played, its song's parts handed over,
    /// after `act`.
    @MainActor
    private func partMissedMostPreview(_ act: (SessionModel) -> Void = { _ in }) -> some View {
        coachPreview(on: .song, minutes: 61) { session in
            // The first stretch's cold run, as a day reaching it has played.
            session.record(.clean)
            let middle = session.steps.firstIndex {
                if case .partMissedMost = $0 { true } else { false }
            }
            session.go(to: middle ?? 0)
            session.previewShows(HowPlayed(), by: previewSongParts)
            act(session)
        }
    }

    /// The bridge found missed most, as a day of misses in it finds it,
    /// and worked on.
    @MainActor
    private func findTheBridgeMissedMost(in session: SessionModel) {
        let misses: [SectionID: Int] = [.bridge: 3, .verse: 1]
        session.missesFound[session.index] = misses
        if let most = SongFocus.Part.missedMost(of: previewSongParts.songParts, misses: misses) {
            session.partsFound[session.index] = .missedMost(most)
        }
        if let song = session.songID {
            session.workOn(.part(song, previewSongParts.songParts[3]))
        }
    }

    #Preview("The part missed most, found") {
        partMissedMostPreview { findTheBridgeMissedMost(in: $0) }
    }

    #Preview("The part missed most, then its song gone") {
        partMissedMostPreview { session in
            findTheBridgeMissedMost(in: session)
            session.libraryChanged(playable: [])
        }
    }

    #Preview("No part missed today") {
        partMissedMostPreview()
    }

    #Preview("Choose a part") {
        ChoosePartSheet(
            parts: previewSongParts.songParts, misses: [.bridge: 3, .verse: 1],
            current: previewSongParts.songParts[3], chose: { _ in }, cancel: {})
    }
#endif
