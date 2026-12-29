import AppKit
import AudioEngine
import Library
import PracticeVocabulary
import SwiftUI

/// The takes recorded along with the song: each heard or not, or deleted.
/// A take plays at the speed and Key it was recorded at.
struct TakesList: View {
    let model: PlayerModel

    var body: some View {
        if let problem = model.recordingProblem {
            InputProblemView(problem: problem)
        }
        if let problem = model.takeProblem {
            VStack(alignment: .leading, spacing: 6) {
                TintedIconLabel.problem(problem.said)
                if let shown = problem.shownInFinder {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([shown])
                    }
                }
            }
        }
        if model.practicing == nil {
            // Record's refusal, the only take problem then, says so too.
            if model.takeProblem == nil { Text(PlayerModel.takesKeptForTheirPlayer) }
        } else if model.othersRecorded {
            // Theirs, which this person may have heard recorded, aren't
            // gone: each person's takes show only to them, and in what
            // they share, which is how a teacher hears a student's.
            Text(
                "Takes others recorded show when they're practicing, or in a report they share "
                    + "with their recordings.")
        }
        if !model.takes.isEmpty || !model.unplayableTakes.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(model.takes.enumerated()), id: \.element.take.id) { index, kept in
                    KeptTakeRow(
                        number: index + 1, line: model.describe(kept, number: index + 1),
                        playsAlongOnly: model.playsAlongOnly(kept),
                        isHeard: Binding(
                            get: { kept.isHeard }, set: { model.setHeard($0, take: kept.take.id) }),
                        delete: { model.deleteTake(kept.take.id, named: "“Take \(index + 1)”") })
                }
                ForEach(model.unplayableTakes) { take in
                    UnplayableTakeRow(
                        take: take, song: model.song.name,
                        showInFinder: {
                            NSWorkspace.shared.activateFileViewerSelecting([model.inFinder(take)])
                        },
                        tryAgain: { model.loadTakes() },
                        delete: { named in
                            switch take.reason {
                            case .missing: model.deleteMissingTake(take.id, named: named)
                            case .unreadable: model.deleteTake(take.id, named: named)
                            }
                        })
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Takes")
            .alert(
                model.takeQuestion?.title ?? "", isPresented: isAsking,
                presenting: model.takeQuestion
            ) { question in
                Button("Delete", role: .destructive) { model.delete(as: question) }
                Button("Cancel", role: .cancel) {}
            } message: { question in
                Text(question.message)
            }
        }
    }

    /// Whether a take's Delete is asking; answered, it asks no more.
    private var isAsking: Binding<Bool> {
        Binding(
            get: { model.takeQuestion != nil },
            set: { if !$0 { model.takeQuestion = nil } })
    }
}

/// A take kept: heard along with the song or not, said with what the
/// song must play at for it to play along where the player holds it
/// out, and its Delete.
private struct KeptTakeRow: View {
    /// Its place in the list, from 1, which names it: "Take 2".
    let number: Int
    /// "Take 2, from 0:12 at 75%".
    let line: String
    /// What the song must play at for it to play along, as the player
    /// holds it out at any other; nil while it plays along.
    let playsAlongOnly: String?
    let isHeard: Binding<Bool>
    let delete: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            // The second text is the checkbox's description, under its
            // title, which the Mac draws small and gray unless told.
            Toggle(isOn: isHeard) {
                Text(line)
                if let playsAlongOnly {
                    Text(playsAlongOnly).font(.body).foregroundStyle(.primary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TrashButton("Delete Take \(number)", help: TrashButton.movesToTheTrash, action: delete)
        }
    }
}

/// A take that can't be played, its recording missing or unreadable:
/// said with what may be why, Try Again for one still being copied or
/// synced, Show in Finder to look, and the way to delete it. VoiceOver
/// hears each button with the take it's for.
private struct UnplayableTakeRow: View {
    let take: TakeFiles.Unplayable
    /// The song's name, whose folder it was saved in.
    let song: String
    let showInFinder: () -> Void
    let tryAgain: () -> Void
    /// Deletes it, given its name: "the take from Dec 14, 2026 at
    /// 9:41 AM".
    let delete: (String) -> Void

    private var recorded: String {
        take.recordedAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var said: String {
        let cant = "The take from \(recorded) can't be played: its recording"
        return switch take.reason {
        case .missing:
            "\(cant) isn't in \(song)'s folder. It may be in another copy of your library, or "
                + "still being copied or synced: click Try Again once that's done. Otherwise, "
                + "delete it."
        case .unreadable:
            "\(cant) can't be read. If it's still being copied or synced, click Try Again "
                + "once that's done."
        }
    }

    /// What Delete does: there's no recording here to move to the Trash
    /// for a take whose recording is missing.
    private var deleteHelp: String {
        switch take.reason {
        case .missing: TakeQuestion.stopsListingIt
        case .unreadable: TrashButton.movesToTheTrash
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                TintedIconLabel.problem(said).acrossTheRow()
                TrashButton("Delete the Take from \(recorded)", help: deleteHelp) {
                    delete("the take from \(recorded)")
                }
            }
            HStack {
                Button("Try Again", action: tryAgain)
                    .accessibilityLabel("Try Again for the Take from \(recorded)")
                Button("Show in Finder", action: showInFinder)
                    .accessibilityLabel("Show the Take from \(recorded) in Finder")
            }
        }
    }
}

/// A take's Delete: a trash can alone, drawn in the text's color, as it
/// is the control itself, not a decoration.
private struct TrashButton: View {
    /// What VoiceOver says it does: "Delete Take 2".
    let title: String
    /// What its help tag says Delete does.
    let help: String
    let action: () -> Void

    /// A take's Delete as it moves the recording to the Trash.
    static let movesToTheTrash =
        "Moves the take's recording to the Trash. Edit › Undo puts it back."

    init(_ title: String, help: String, action: @escaping () -> Void) {
        self.title = title
        self.help = help
        self.action = action
    }

    var body: some View {
        Button(title, systemImage: "trash", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.primary)
            .help(help)
    }
}

#Preview("Takes: nobody practicing, the people not read, Record pressed") {
    let model = PlayerModel.preview(practicing: nil)
    model.takeProblem = TakeProblem(said: PlayerModel.nobodyPracticing)
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Takes: others recorded some too") {
    let model = PlayerModel.preview()
    model.othersRecorded = true
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Takes: one missing, one that can't be read") {
    let model = PlayerModel.preview()
    let monday = Date(timeIntervalSince1970: 1_796_040_000)
    model.unplayableTakes = [
        TakeFiles.Unplayable(id: UUID(), recordedAt: monday, reason: .missing),
        TakeFiles.Unplayable(id: UUID(), recordedAt: monday + 600, reason: .unreadable),
    ]
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Takes: one playing along, one held out at the speed and Key it was recorded at") {
    TakesList(model: .previewWithTakes())
        .frame(width: 720)
        .padding()
}

#Preview("Takes: one playing along, one held out, at the session's width") {
    TakesList(model: .previewWithTakes())
        .frame(width: 260)
        .padding()
}

#Preview("Takes: nothing to record from") {
    let model = PlayerModel.preview()
    model.recordingProblem = .noInput
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Takes: one that can't be deleted, its folder locked, at the session's width") {
    let model = PlayerModel.preview()
    let failure = LibraryProblems.TakeFolderFailure.notAllowed(
        folder: URL(filePath: "/Music/PracticeKit/Harbor Road/takes", directoryHint: .isDirectory))
    model.takeProblem = TakeProblem(
        said: "Couldn't delete the take. "
            + failure.whatToDo(song: "Harbor Road", then: "try again"),
        shownInFinder: failure.folderToShow)
    return TakesList(model: model)
        .frame(width: 260)
        .padding()
}

#Preview("Takes: one whose recording couldn't go to the Trash, for no reason named") {
    let model = PlayerModel.preview()
    model.takeProblem = TakeProblem(
        said: PlayerModel.recordingNotDeleted,
        shownInFinder: URL(filePath: "/Music/PracticeKit/Harbor Road/takes/take.flac"))
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Takes: one missing, one that can't be read, at the session's width") {
    let model = PlayerModel.preview()
    let monday = Date(timeIntervalSince1970: 1_796_040_000)
    model.unplayableTakes = [
        TakeFiles.Unplayable(id: UUID(), recordedAt: monday, reason: .missing),
        TakeFiles.Unplayable(id: UUID(), recordedAt: monday + 600, reason: .unreadable),
    ]
    return TakesList(model: model)
        .frame(width: 260)
        .padding()
}

#if DEBUG
    /// Delete's question for a take named `named` (``AlertWords``), as
    /// `reason` asks it.
    @MainActor
    private func deleteWords(_ reason: TakeQuestion.Reason, named: String) -> some View {
        let question = TakeQuestion(take: UUID(), named: named, reason: reason)
        return AlertWords(
            title: question.title, message: question.message, buttons: ["Delete", "Cancel"],
            destructive: "Delete", hasDefault: false)
    }

    #Preview("Delete a take, on a drive with no Trash") {
        deleteWords(.forGood, named: "“Take 3”")
    }

    #Preview("Delete a take whose recording is missing") {
        deleteWords(.recordingMissing, named: "the take from Dec 14, 2026 at 9:41 AM")
    }
#endif

extension PlayerModel {
    /// The sample song with two takes kept, both heard: one from 0:12 as
    /// the song plays, and one from 1:05 recorded at 75% and Key up 2
    /// frets, which the player holds out. For previews.
    fileprivate static func previewWithTakes() -> PlayerModel {
        let model = PlayerModel.preview()
        let rate = model.player?.sampleRate ?? 1
        let monday = Date(timeIntervalSince1970: 1_796_040_000)
        let samples = [Float](repeating: 0, count: 10)
        model.takes = [
            TakeFiles.Kept(
                take: Take(samples: samples, sourceStart: Int(12 * rate), speed: 1),
                isHeard: true, recordedAt: monday),
            TakeFiles.Kept(
                take: Take(
                    samples: samples, sourceStart: Int(65 * rate), speed: 0.75,
                    pitch: PlayedPitch(keyShift: .up(2))),
                isHeard: true, recordedAt: monday + 600),
        ]
        return model
    }
}
