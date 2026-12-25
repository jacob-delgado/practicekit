import Coaching
import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// A review's run through its song: the run asked for, then, for a miss,
/// whether it kept going and where it slipped, answered on the same two
/// keys as Clean and Miss, which is all a pedal sends.
struct RunThroughCoach: View {
    let model: SessionModel
    /// What the run through waits for.
    let wait: CoachStage.RunThroughWait
    @FocusedValue(\.player) private var player

    var body: some View {
        switch wait {
        case .run:
            // Nothing asked of a song that can't play: its page says what
            // to do instead.
            if model.asksForRuns {
                runAsked
            }
        case .ifItKeptGoing:
            if let line = model.stepFirstRunLine { Text(line) }
            KeyBackLine(model: model)
            Text("Did you keep going to the end?").fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
            Text(
                "Kept going: wrong notes or chords, but you stayed with the band. Stopped: you stopped, or lost your place and sat out. Came back in at the next verse or chorus? That's Kept Going."
            )
            .fixedSize(horizontal: false, vertical: true)
        case .whereItSlipped(let parts):
            if let line = model.stepFirstRunLine { Text(line) }
            KeyBackLine(model: model)
            Text("Where did it slip?").fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
            Text("More than one place? Pick the one that threw you off most.")
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 6) {
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    Button(part.name) { model.runThroughSlipped(in: part) }
                        .help(index < 9 ? "\(part.name) (\(index + 1))" : part.name)
                        .accessibilityHint(index < 9 ? "Or press \(index + 1)." : "")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Parts")
            .disabled(!model.canMark(.miss))
            HStack(spacing: 4) {
                // Delete, as the Session menu's Skip says: what a pedal
                // sends.
                Button(model.markTitle(.miss)) { model.runThroughSlipped(in: nil) }
                    .help("Skip (Delete)")
                    .accessibilityHint("Or press Delete.")
                KeyCap(symbol: "⌫", key: "Delete")
            }
            .disabled(!model.canMark(.miss))
        }
    }

    /// The run through asked for, and the one button that sets it up.
    @ViewBuilder
    private var runAsked: some View {
        Text(model.runThroughPrompt).fixedSize(horizontal: false, vertical: true)
        // One button sets the run up: a part is looped as it sets the
        // tempo, not by a second button beside it.
        if let player {
            if model.review?.kind == .review {
                FullSpeedGuitarOff(player: player, part: model.reviewPart) {
                    model.setUpForTheTest(on: $0, looping: $1)
                }
            } else if let part = model.reviewPart {
                LoopPart(player: player, part: part, bpm: model.runThroughLeftOff?.bpm) {
                    model.forgetPlayed(on: $0)
                }
            } else if let leftOff = model.runThroughLeftOff {
                LeftOffTempo(player: player, bpm: leftOff.bpm, why: leftOff.why) {
                    model.forgetPlayed(on: $0)
                }
            }
        }
        if let warning = model.wholeRunLoopWarning {
            ClearTheLoop(warning: warning, player: player)
        }
    }
}

/// How a rated run through went, and what comes after it: for a learned
/// song fading, a move back to Working On.
struct RunThroughOutcome: View {
    let model: SessionModel
    @FocusedValue(\.player) private var player
    @Environment(SongStatusModel.self) private var songStatus: SongStatusModel?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let line = model.stepFirstRunLine {
                if model.coach.firstRun == .clean {
                    TintedIconLabel.success(line)
                } else {
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
            }
            KeyBackLine(model: model)
            if let outcome = model.runThroughOutcome {
                Text(outcome).fixedSize(horizontal: false, vertical: true)
            }
            if let next = model.runThroughNext {
                Text(next).fixedSize(horizontal: false, vertical: true)
            }
            if let onceMore = model.onceMoreSaid {
                Text(onceMore).fixedSize(horizontal: false, vertical: true)
            }
            if let player, model.asksForRuns,
                case .loopingTheSlip(let slippedIn, _) = model.coachStage
            {
                if let part = slippedIn {
                    LoopPart(player: player, part: part, bpm: model.slipLoopBPM) {
                        model.forgetPlayed(on: $0)
                    }
                } else if model.runThroughNext != nil, let bpm = model.slipLoopBPM {
                    LeftOffTempo(player: player, bpm: bpm, why: "a little slower than the run") {
                        model.forgetPlayed(on: $0)
                    }
                }
            }
            if let fading = model.fadingLine, let player, let songStatus {
                if songStatus.status(of: player.song)?.canPlay == true {
                    Text(fading).fixedSize(horizontal: false, vertical: true)
                    Button("Move to Working On") { songStatus.set(.workingOn, for: player.song) }
                        .help("Move \(player.song.name) back to Working On in your songs")
                } else {
                    Text("\(player.song.name) is back in Working On.")
                }
            }
        }
    }
}

#if DEBUG
    /// The parts a preview's review asks about, in place of a player's.
    @MainActor private let previewParts = PreviewStepPlayer(parts: [
        SongFocus.Part(id: .verse, name: "Verse", seconds: 10...40),
        SongFocus.Part(id: .chorus1, name: "Chorus", seconds: 40...65),
        SongFocus.Part(id: .bridge, name: "Bridge", seconds: 95...120),
        SongFocus.Part(id: .chorus2, name: "Chorus", seconds: 120...150),
    ])

    #Preview("Review, its run asked for") {
        coachPreview(on: .review)
    }

    #Preview("Review missed: did it keep going?") {
        coachPreview(on: .review) { session in
            session.record(.miss)
            // As it shows a moment after it appears, taking answers.
            session.questionGate = .open
        }
    }

    #Preview("Review missed: did it keep going? Then its song gone") {
        coachPreview(on: .review) { session in
            session.record(.miss)
            // As it shows a moment after it appears, taking answers.
            session.questionGate = .open
            session.libraryChanged(playable: [])
        }
    }

    #Preview("Review missed: where did it slip?") {
        coachPreview(on: .review) { session in
            session.previewShows(HowPlayed(), by: previewParts)
            session.record(.miss)
            session.answer(.ended(.stopped))
            // As it shows a moment after it appears, taking answers.
            session.questionGate = .open
        }
    }

    #Preview("Review stopped in the bridge") {
        coachPreview(on: .review) { session in
            session.previewShows(HowPlayed(), by: previewParts)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
        }
    }

    #Preview("Review of a learned song, to set up") {
        // A session on another song reviews the one the library can play.
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong)
            .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review too short for its song: one part") {
        // Four minutes and a half at full speed, in a step of three or so.
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong) { session in
            session.previewShows(
                HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, songSeconds: 270), by: previewParts)
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review stopped in the bridge, to loop") {
        coachPreview(on: .review) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92), by: previewParts)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review stopped in the bridge, then its song gone") {
        coachPreview(on: .review) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92), by: previewParts)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
            session.libraryChanged(playable: [])
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review's bridge held: once more") {
        coachPreview(on: .review) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92), by: previewParts)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
            for _ in 1...3 { session.record(.clean) }
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review once more: missed, back to the loop") {
        coachPreview(on: .review) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92), by: previewParts)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
            for _ in 1...3 { session.record(.clean) }
            session.record(.miss)
        }
    }

    #Preview("Review once more: clean") {
        coachPreview(on: .review) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92), by: previewParts)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
            for _ in 1...4 { session.record(.clean) }
        }
    }

    #Preview("A learned song stopped again: back to Working On?") {
        // The library's own groups, so the button moves the song there.
        var status: SongStatusModel?
        return coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong) { session in
            session.record(.miss)
            session.answer(.ended(.stopped))
        } prepared: { library in
            stoppedReview(of: PreviewLibrary.typicalSong, in: library)
            let model = SongStatusModel(
                for: library.person, journal: library.journal,
                problems: library.problems.owned(by: nil))
            // Heard as a window hears it, so Move to Working On shows.
            library.journal.onSongStatusChange = { [weak model] in model?.refresh() }
            model.refresh()
            status = model
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
        .environment(status)
    }

    /// A review of `song` last week in `library` that stopped, the song
    /// learned the day before.
    @MainActor
    private func stoppedReview(of song: Song, in library: PreviewLibrary) {
        let journal = library.journal
        guard let person = library.person else { return }
        let lastWeek = Date.now.addingTimeInterval(-7 * 86_400)
        library.problems.attempt(.notSaved("the preview's earlier review")) {
            // Learned before it, so the review counts: moved out first,
            // as the preview library learned it today.
            try journal.setStatus(
                .workingOn, of: song.id, for: person, at: lastWeek - 2 * 86_400)
            try journal.setStatus(
                .ableToPlay, of: song.id, for: person, at: lastWeek - 86_400)
            let session = try journal.startSession(
                for: person, song: nil,
                steps: [SessionStep.Plan(step: .review, minutes: 10, item: .song(song.id))],
                at: lastWeek)
            guard let step = session.orderedSteps.first else { return }
            try journal.recordRep(
                clean: false, coldRun: false, tempo: .song(speed: 1), in: step,
                at: lastWeek + 60)
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .stopped), ofRunAt: lastWeek + 60,
                in: step)
            // Ended, as every session before today's is: what a start
            // reads of its reviews is kept as one ends.
            try journal.finish(session, at: lastWeek + 600, pausedSeconds: 0)
        }
    }

    #Preview("Review clean, slower than the test") {
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong) { session in
            session.previewShows(HowPlayed(tempoBPM: 80, fullSpeedBPM: 92, guitar: .silent))
            session.record(.clean)
        }
    }

    #Preview("Review clean, at full speed with the guitar off") {
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent))
            session.record(.clean)
        }
    }

    #Preview("Review asked for, a loop on") {
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong) { session in
            session.previewShows(
                HowPlayed(
                    tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent,
                    covering: .section(id: .bridge, name: "Bridge", loop: 60...75)))
        }
    }
#endif
