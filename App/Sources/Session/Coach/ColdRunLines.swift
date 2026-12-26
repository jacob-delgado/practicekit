import Coaching
import Practice
import PracticeVocabulary
import SwiftUI

/// A step for the cold run alone, once the day's cold run is played: how
/// it went, when it was played here, and on to the next step.
struct ColdRunDone: View {
    /// What the step says once its cold run is played here.
    static let played = "That's today's cold run. Go on with Next Step (⌘→)."

    let model: SessionModel

    var body: some View {
        if let coldRun = model.stepFirstRunLine {
            FirstRunLine(line: coldRun, coldRun: model.coach.coldRun)
            ColdRunCountedLine(model: model)
            KeyBackLine(model: model)
            Text(Self.played)
        } else {
            Text("Today's cold run came earlier. Go on with Next Step (⌘→).")
        }
    }
}

/// A clean cold run that counted toward playing the song alone, said
/// under it as it is marked (the session says it to VoiceOver as it
/// happens): the count of clean in a row starts after it, at none, and
/// would otherwise be all the screen says of the day the person earned.
struct ColdRunCountedLine: View {
    let model: SessionModel

    var body: some View {
        if model.coach.coldRun == .clean, let milestone = model.coldRunMilestone {
            let said = milestone.said(playing: model.songName ?? "the song")
            Group {
                switch milestone {
                case .day: Text(said).fixedSize(horizontal: false, vertical: true)
                case .songLearned: TintedIconLabel.success(said, systemImage: "checkmark.seal.fill")
                }
            }
            // The last day as weighty as the first: its seal is hidden from
            // VoiceOver, and the weight carries it above the run's line.
            .fontWeight(.semibold)
        }
    }
}

/// Key given back after the cold run, said, as the song moves under the
/// person's hands (the session says it to VoiceOver as it happens).
struct KeyBackLine: View {
    let model: SessionModel

    var body: some View {
        if let move = model.keyGivenBack {
            Text(move.backSaid).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// How the step's first run went: behind a green check when clean.
struct FirstRunLine: View {
    /// What a missed cold run is for.
    static let missedColdRunMeans = "That's normal for a cold run: it shows what to work on today."

    let line: String
    /// The day's cold run, when this was it; nil for a later sitting's
    /// first run.
    let coldRun: Rep?

    var body: some View {
        if coldRun == .clean {
            TintedIconLabel.success(line)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(line)
                // A novice rarely plays the cold run clean, and the bar
                // stays where it is; what the miss is for keeps it from
                // reading as a failure.
                if coldRun == .miss {
                    Text(Self.missedColdRunMeans)
                }
            }
            // Wrapped in the narrow panel beside the steps, never cut short.
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview("Cold run due, a loop on") {
    coachPreview(on: .song) { session in
        session.previewShows(
            HowPlayed(
                tempoBPM: 92, fullSpeedBPM: 92,
                covering: .section(id: .chorus, name: "Chorus", loop: 30...45)))
    }
}

#Preview("After a clean cold run at 72 of 92 BPM") {
    coachPreview(on: .song) { session in
        session.previewShows(HowPlayed(tempoBPM: 72, fullSpeedBPM: 92))
        session.record(.clean)
    }
}

#Preview("After a missed cold run at full speed, with the guitar off") {
    coachPreview(on: .song) { session in
        session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent))
        session.record(.miss)
    }
}

// The earlier day is recorded as UI tests record it, which only a debug
// build has.
#if DEBUG
    #Preview("Cold run first, the song held at full speed") {
        // Set up as the step sets it, with no engine.
        let player = PlayerModel.preview()
        player.turnGuitarOff()
        return coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent))
        } prepared: { library in
            held(at: 92, in: library)
        }
        .focusedSceneValue(\.player, player)
    }

    #Preview("Cold run first, the guitar kept on") {
        coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92))
        } prepared: { library in
            held(at: 92, in: library)
        }
        // A player with the song's guitar heard, which the button sets.
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Cold run first, set up as it counts, armed for the teacher") {
        // Set up as the step sets it, with no engine.
        let player = PlayerModel.preview(playback: .paused(.armed))
        player.turnGuitarOff()
        return coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent))
        } prepared: { library in
            held(at: 92, in: library)
        }
        .focusedSceneValue(\.player, player)
    }

    #Preview("After a cold run slower than where the song was left off") {
        coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 72, fullSpeedBPM: 92))
            session.record(.clean)
        } prepared: { library in
            held(at: 80, in: library)
        }
    }

    #Preview("After a cold run slower than where the song was left off, then its song gone") {
        coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 72, fullSpeedBPM: 92))
            session.record(.clean)
            session.libraryChanged(playable: [])
        } prepared: { library in
            held(at: 80, in: library)
        }
    }

    /// `library`'s person holding its typical song at `bpm` yesterday.
    @MainActor
    private func held(at bpm: Int, in library: PreviewLibrary) {
        let journal = library.journal
        guard let person = library.person else { return }
        let song = PreviewLibrary.typicalSong.id
        library.problems.attempt(.notSaved("the song's earlier day")) {
            try UITestHistory.practice(
                UITestHistory.Held(song: song, bpm: bpm, after: .nothing),
                by: person, in: journal, before: .now)
        }
    }
#endif

#Preview("First run, the day's cold run played") {
    // An hour plays the song in each of its two stretches.
    coachPreview(on: .song, minutes: 60) { session in
        session.record(.clean)
        if let later = session.kinds.lastIndex(of: .song) { session.go(to: later) }
    }
}

#Preview("A cold run of its own, played") {
    coachPreview(on: .song, drills: [.warmUp, .changes]) { session in
        session.previewShows(HowPlayed(tempoBPM: 72, fullSpeedBPM: 92))
        session.record(.clean)
    }
}

#Preview("A cold run of its own, played in the song's step first") {
    coachPreview(on: .song, drills: [.warmUp, .changes]) { session in
        let coldRun = session.index
        if let reps = session.kinds.lastIndex(of: .song) { session.go(to: reps) }
        session.record(.miss)
        session.go(to: coldRun)
    }
}
