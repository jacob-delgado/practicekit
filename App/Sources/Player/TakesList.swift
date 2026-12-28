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
                        Button("Delete Take \(index + 1)", systemImage: "trash") {
                            model.deleteTake(kept.take.id)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                ForEach(model.unplayableTakes) { take in
                    UnplayableTakeRow(take: take) { model.deleteTake(take.id) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Takes")
        }
    }
}

/// A take whose sound can't be played, missing or unreadable: said, with
/// the way to delete it.
private struct UnplayableTakeRow: View {
    let take: TakeFiles.Unplayable
    let delete: () -> Void

    private var recorded: String {
        take.recordedAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var said: String {
        switch take.reason {
        case .missing:
            "Recording missing: the take from \(recorded) isn't in the song's folder."
        case .unreadable:
            "The take from \(recorded) can't be played: its sound couldn't be read."
        }
    }

    var body: some View {
        HStack {
            Label(said, systemImage: "exclamationmark.triangle")
            Button("Delete the Take from \(recorded)", systemImage: "trash", action: delete)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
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
