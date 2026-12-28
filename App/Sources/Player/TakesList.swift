import AppKit
import AudioEngine
import Library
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
                if let folder = problem.folder {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([folder])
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
                    HStack {
                        Toggle(
                            model.describe(kept, number: index + 1),
                            isOn: Binding(
                                get: { kept.isHeard },
                                set: { model.setHeard($0, take: kept.take.id) }))
                        TrashButton(
                            "Delete Take \(index + 1)", help: TrashButton.movesToTheTrash
                        ) { model.deleteTake(kept.take.id) }
                    }
                }
                ForEach(model.unplayableTakes) { take in
                    UnplayableTakeRow(
                        take: take, song: model.song.name,
                        showInFinder: {
                            NSWorkspace.shared.activateFileViewerSelecting([model.inFinder(take)])
                        },
                        tryAgain: { model.loadTakes() }, delete: { model.deleteTake(take.id) })
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Takes")
        }
    }
}

/// A take that can't be played, its recording missing or unreadable:
/// said with what may be why, Show in Finder to look, Try Again for one
/// that can't be read yet, and the way to delete it.
private struct UnplayableTakeRow: View {
    let take: TakeFiles.Unplayable
    /// The song's name, whose folder it was saved in.
    let song: String
    let showInFinder: () -> Void
    let tryAgain: () -> Void
    let delete: () -> Void

    private var recorded: String {
        take.recordedAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var said: String {
        let cant = "The take from \(recorded) can't be played: its recording"
        return switch take.reason {
        case .missing:
            "\(cant) isn't in \(song)'s folder. It may be in another copy of your library, or "
                + "still being copied or synced."
        case .unreadable:
            "\(cant) can't be read. If it's still being copied or synced, click Try Again "
                + "once that's done."
        }
    }

    /// What Delete does: there's no recording here to move to the Trash
    /// for a take whose recording is missing.
    private var deleteHelp: String {
        switch take.reason {
        case .missing:
            "Removes the take from your list only: its recording isn't here to move to the "
                + "Trash. Edit › Undo puts it back."
        case .unreadable: TrashButton.movesToTheTrash
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                TintedIconLabel.problem(said).acrossTheRow()
                TrashButton("Delete the Take from \(recorded)", help: deleteHelp, action: delete)
            }
            HStack {
                if take.reason == .unreadable { Button("Try Again", action: tryAgain) }
                Button("Show in Finder", action: showInFinder)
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
        folder: failure.folderToShow)
    return TakesList(model: model)
        .frame(width: 260)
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
