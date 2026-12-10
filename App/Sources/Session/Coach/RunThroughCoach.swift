import Journal
import Library
import Practice
import SwiftUI

/// A review's run through its song: the run asked for, then, for a miss,
/// whether it kept going and where it slipped, answered on the same two
/// keys as Clean and Miss, which is all a pedal sends.
struct RunThroughCoach: View {
    let model: SessionModel
    let runThrough: RunThrough
    @FocusedValue(\.player) private var player

    var body: some View {
        switch runThrough.phase {
        case .awaitingRun:
            Text(model.runThroughPrompt).fixedSize(horizontal: false, vertical: true)
            // One button sets the run up: a part is looped as it sets the
            // tempo, not by a second button beside it.
            if let player {
                if model.review?.kind == .review {
                    FullSpeedGuitarOff(player: player, part: model.reviewPart)
                } else if let part = model.reviewPart {
                    LoopPart(player: player, part: part, bpm: model.runThroughLeftOffBPM)
                } else if let bpm = model.runThroughLeftOffBPM {
                    LeftOffTempo(player: player, bpm: bpm)
                }
            }
            // Above the buttons it decides.
            Text(model.practiceStep.cleanMeans).fixedSize(horizontal: false, vertical: true)
            if let warning = model.wholeRunLoopWarning {
                ClearTheLoop(warning: warning, player: player)
            }
            MarkButtons { model.record($0) }
                .disabled(!model.canRecordRep)
        case .askingIfItKeptGoing:
            if let line = model.stepFirstRunLine { Text(line) }
            Text("Did you keep going to the end?").fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
            Text(
                "Kept going: wrong notes or chords, but you stayed with the band. Stopped: you stopped, or lost your place and sat out. Came back in at the next chord? That's Kept Going."
            )
            .fixedSize(horizontal: false, vertical: true)
            MarkButtons(clean: model.markTitle(.clean), miss: model.markTitle(.miss)) {
                model.record($0)
            }
            .disabled(!model.canMark(.clean))
        case .askingWhereItSlipped(_, let parts):
            if let line = model.stepFirstRunLine { Text(line) }
            Text("Where did it slip?").fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
            Text("More than one place? Pick the one that threw you off most.")
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 6) {
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    let name = Self.name(of: part, among: parts)
                    Button(name) { model.runThroughSlipped(in: part) }
                        .help(index < 9 ? "\(name) (\(index + 1))" : name)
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
        case .rated:
            RunThroughOutcome(model: model)
        }
    }

    /// `part`'s name, numbered in the song's order when another of
    /// `parts` has the same ("Chorus 2"), so each button says which.
    static func name(of part: SongFocus.Part, among parts: [SongFocus.Part]) -> String {
        let same = parts.filter { $0.name == part.name }
        guard same.count > 1, let number = same.firstIndex(of: part) else { return part.name }
        return "\(part.name) \(number + 1)"
    }
}

/// How a rated run through went, and what comes after it: for a learned
/// song slipping away, a move back to Working On.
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
            if let outcome = model.runThroughOutcome {
                Text(outcome).fixedSize(horizontal: false, vertical: true)
            }
            if let next = model.runThroughNext {
                Text(next).fixedSize(horizontal: false, vertical: true)
            }
            if let onceMore = model.onceMoreSaid {
                Text(onceMore).fixedSize(horizontal: false, vertical: true)
            }
            if let player, model.isRepairing {
                if let part = model.slippedPart {
                    LoopPart(player: player, part: part, bpm: model.slipLoopBPM)
                } else if model.runThroughNext != nil, let bpm = model.slipLoopBPM {
                    LeftOffTempo(player: player, bpm: bpm, why: "a little slower than the run")
                }
            }
            if let slipping = model.slippingLine, let player, let songStatus {
                if songStatus.status(of: player.song)?.canPlay == true {
                    Text(slipping).fixedSize(horizontal: false, vertical: true)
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
    @MainActor
    private final class PreviewParts: RunsPlayed {
        let songParts = [
            SongFocus.Part(id: "verse", name: "Verse", seconds: 10...40),
            SongFocus.Part(id: "chorus-1", name: "Chorus", seconds: 40...65),
            SongFocus.Part(id: "bridge", name: "Bridge", seconds: 95...120),
            SongFocus.Part(id: "chorus-2", name: "Chorus", seconds: 120...150),
        ]
        func takePlayed() -> PlayedSinceLastRun? { nil }
        func forgetPlayed() {}
        func runMarked() {}
        func endTheRun() {}
    }

    @MainActor private let previewParts = PreviewParts()

    #Preview("Review, its run asked for") {
        coachPreview(on: .review)
    }

    #Preview("Review missed: did it keep going?") {
        coachPreview(on: .review) { session in
            session.record(.miss)
            // As it shows a moment after it appears, taking answers.
            session.questionAskedAt = .distantPast
        }
    }

    #Preview("Review missed: where did it slip?") {
        coachPreview(on: .review) { session in
            session.runsPlayed = previewParts
            session.record(.miss)
            session.answer(.ended(.stopped))
            // As it shows a moment after it appears, taking answers.
            session.questionAskedAt = .distantPast
        }
    }

    #Preview("Review stopped in the bridge") {
        coachPreview(on: .review) { session in
            session.runsPlayed = previewParts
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
            session.runsPlayed = previewParts
            session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, songSeconds: 270)
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review stopped in the bridge, to loop") {
        coachPreview(on: .review) { session in
            session.runsPlayed = previewParts
            session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review's bridge held: once more") {
        coachPreview(on: .review) { session in
            session.runsPlayed = previewParts
            session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
            for _ in 1...3 { session.record(.clean) }
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review once more: missed, back to the loop") {
        coachPreview(on: .review) { session in
            session.runsPlayed = previewParts
            session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92)
            session.record(.miss)
            session.answer(.ended(.stopped))
            session.runThroughSlipped(in: previewParts.songParts[2])
            for _ in 1...3 { session.record(.clean) }
            session.record(.miss)
        }
    }

    #Preview("Review once more: clean") {
        coachPreview(on: .review) { session in
            session.runsPlayed = previewParts
            session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92)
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
            status = SongStatusModel(journal: library.journal, problems: library.problems)
            status?.refresh(for: library.person)
        }
        .focusedSceneValue(\.player, PlayerModel.preview())
        .environment(status)
    }

    /// A review of `song` last week in `library` that stopped, the song
    /// learned the day before.
    @MainActor
    private func stoppedReview(of song: Song, in library: PreviewLibrary) {
        guard let journal = library.journal, let person = library.person else { return }
        let lastWeek = Date.now.addingTimeInterval(-7 * 86_400)
        library.problems.attempt(.notSaved("the preview's earlier review")) {
            // Learned before it, so the review counts.
            try journal.setStatus(
                .ableToPlay, of: song.relativePath, for: person, at: lastWeek - 86_400)
            let session = try journal.startSession(
                for: person, plannedMinutes: 10, songPath: nil,
                steps: [
                    SessionStep.Plan(
                        kind: StepKind.review.rawValue, minutes: 10, title: song.name,
                        item: PracticeItem.song(path: song.relativePath).key)
                ],
                at: lastWeek)
            guard let step = session.orderedSteps.first else { return }
            try journal.recordRep(
                clean: false, coldRun: false, tempoBPM: 92, in: step, at: lastWeek + 60)
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .stopped), in: step)
        }
    }

    #Preview("Review clean, slower than the test") {
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong) { session in
            session.songPlaying = HowPlayed(tempoBPM: 80, fullSpeedBPM: 92, guitar: .silent)
            session.record(.clean)
        }
    }

    #Preview("Review clean, at full speed with the guitar off") {
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong) { session in
            session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent)
            session.record(.clean)
        }
    }

    #Preview("Review asked for, a loop on") {
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong) { session in
            session.songPlaying = HowPlayed(
                tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent,
                covering: .section(id: "bridge", name: "Bridge", loop: 60...75))
        }
    }
#endif
