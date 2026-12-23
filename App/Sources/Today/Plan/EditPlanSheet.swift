import Practice
import PracticeVocabulary
import SwiftUI

/// Changing the plan before it starts (docs/design.md, *Today*): each
/// step's minutes, its place, and which steps there are; the total follows.
/// A step is moved or removed as a Mac list's row is: selected, then the
/// buttons under the list, their keys or its context menu. Done keeps the
/// changes, Cancel drops them, and Reset to Suggested goes back to the plan
/// as suggested.
struct EditPlanSheet: View {
    /// What can be added: the chosen items and the method's steps.
    let offered: [PracticeStep]
    /// The steps in words.
    let names: StepNames
    /// The heading for a plan of so many minutes, as Today heads it: a long
    /// day's sitting says which, and of how many minutes.
    let title: (Int) -> String
    /// The plan as edited, or nil when cancelled.
    let done: (PlanDraft?) -> Void
    @State private var draft: PlanDraft
    @State private var selection: PlannedStep.ID?
    /// The most steps the list has held since the sheet opened, which it
    /// keeps room for: a step removed leaves its row, so the buttons under
    /// the list stay under the pointer.
    @State private var roomForRows: Int
    /// A step's row: its name over what it works on, beside − and +.
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 44

    /// The rows the list shows before it scrolls: nine and half of the
    /// next, so a longer plan shows there is more. A full plan's nine
    /// steps fit whole, with the rest of the sheet, on a 13-inch laptop.
    private static let rowsInSight = 9.5
    /// The rows a window too short for the sheet leaves the list, which
    /// scrolls rather than push Done off the screen.
    private static let fewestRowsInSight = 4.5
    /// The list's margin above its first row and below its last.
    private static let listMargins: CGFloat = 12

    /// `draft` to edit, headed by `title`; `selected` the step selected to
    /// start with.
    init(
        draft: PlanDraft, offered: [PracticeStep], names: StepNames,
        title: @escaping (Int) -> String, selected: PlannedStep.ID? = nil,
        done: @escaping (PlanDraft?) -> Void
    ) {
        _draft = State(initialValue: draft)
        _selection = State(initialValue: selected)
        _roomForRows = State(initialValue: draft.steps.count)
        self.offered = offered
        self.names = names
        self.title = title
        self.done = done
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit Plan").sheetTitleStyle()
            Text(title(draft.totalMinutes))
                .font(.headline).monospacedDigit()
                .accessibilityAddTraits(.updatesFrequently)
            if isTooShort {
                Text("A session is at least \(SessionPlan.shortest) minutes.")
            }
            VStack(alignment: .leading, spacing: 8) {
                steps
                arranging
            }
            adding
            controls
        }
        .padding(20)
        // Wide enough for four of the steps to add in a row.
        .frame(width: 620)
        .onChange(of: draft.steps.count) { _, count in roomForRows = max(roomForRows, count) }
        // Its own width, and no taller than the window it hangs from.
        .presentationSizing(.page.fitted(horizontal: true, vertical: false))
    }

    private var steps: some View {
        List(selection: $selection) {
            ForEach(draft.steps) { step in
                // In a stack of its own: a preview crashes in SwiftUI's
                // list when a row's type is an opaque view declared in
                // the file it previews (App/CLAUDE.md, Previews).
                HStack { row(step) }.tag(step.id)
            }
            .onMove(perform: move)
        }
        // Every row as tall, so the list's height shows whole rows.
        .environment(\.defaultMinListRowHeight, rowHeight)
        .onDeleteCommand(perform: removeSelection)
        .contextMenu(forSelectionType: PlannedStep.ID.self) { ids in
            if let id = ids.first {
                Button("Remove Step") { remove(id) }
                    .disabled(!canRemove)
            }
        }
        .accessibilityLabel("Steps")
        .frame(minHeight: shortestListHeight, idealHeight: listHeight, maxHeight: listHeight)
    }

    private func row(_ step: PlannedStep) -> some View {
        let title = names.title(of: step, in: draft.steps)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail = names.detail(of: step, in: draft.steps) {
                    Text(detail).font(.caption)
                }
            }
            Spacer()
            if step.kind.isTimed {
                PlusMinus(
                    "\(title) minutes",
                    value: Binding(get: { step.minutes }, set: { setMinutes($0, of: step.id) }),
                    in: PlanDraft.minutesPerStep,
                    names: .init(fewer: "Fewer \(title) Minutes", more: "More \(title) Minutes"),
                    text: step.kind.minutesSaid(step.minutes),
                    spoken: step.kind.minutesSpoken(step.minutes), minWidth: 48
                )
                .fixedSize()
            } else {
                // Tune takes none of the time chosen: nothing to change.
                Text(step.kind.minutesSaid(step.minutes))
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    /// Moving and removing the selected step, under the list's leading
    /// edge as a Mac list's buttons are; until a step is selected, a line
    /// says why they are off.
    private var arranging: some View {
        HStack {
            // As a Mac list moves a row: select it, then Move Up or Down
            // (⌥⌘↑, ⌥⌘↓), or drag it.
            Button("Move Up") { moveSelection(by: -1) }
                .keyboardShortcut(.upArrow, modifiers: [.option, .command])
                .disabled(!canMoveSelection(by: -1))
                .help(hasSelection ? "Move the selected step up (⌥⌘↑)" : Self.selectFirst)
            Button("Move Down") { moveSelection(by: 1) }
                .keyboardShortcut(.downArrow, modifiers: [.option, .command])
                .disabled(!canMoveSelection(by: 1))
                .help(hasSelection ? "Move the selected step down (⌥⌘↓)" : Self.selectFirst)
            Button("Remove Step", action: removeSelection)
                .disabled(!hasSelection || !canRemove)
                .help(
                    canRemove
                        ? "Remove the selected step (Delete)" : "A plan keeps at least one step")
            if !hasSelection {
                Text("Select a step to move or remove it.")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Why Move Up and Move Down are off with nothing selected, and the
    /// other way to move a step.
    private static let selectFirst = "Select a step to move it, or drag it."

    private var controls: some View {
        HStack {
            Button("Reset to Suggested") { draft.reset() }
                .disabled(!draft.isEdited)
            Spacer()
            Button("Cancel", role: .cancel) { done(nil) }
                .keyboardShortcut(.cancelAction)
            Button("Done") { done(draft) }
                .keyboardShortcut(.defaultAction)
                .disabled(isTooShort)
        }
    }

    /// A button for each step that can be added, in sight rather than in a
    /// menu, so every one is a press away for assistive apps too.
    private var adding: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Add a Step").font(.subheadline.weight(.semibold))
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)],
                alignment: .leading, spacing: 6
            ) {
                ForEach(Array(offered.enumerated()), id: \.offset) { _, step in
                    Button {
                        add(step)
                    } label: {
                        Label(names.title(ofAdding: step, to: draft.steps), systemImage: "plus")
                    }
                    .help(title(of: step))
                    .accessibilityLabel("Add \(title(of: step))")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Add a Step")
        }
    }

    private var isTooShort: Bool { draft.totalMinutes < SessionPlan.shortest }

    /// Tall enough for ``roomForRows``, up to ``rowsInSight``: no space
    /// under a short plan, and half a row showing under a long one.
    private var listHeight: CGFloat {
        CGFloat(min(Double(roomForRows), Self.rowsInSight)) * rowHeight + Self.listMargins
    }

    /// As tall as the list gets in a short window.
    private var shortestListHeight: CGFloat {
        min(listHeight, CGFloat(Self.fewestRowsInSight) * rowHeight + Self.listMargins)
    }

    /// Whether a step in the list is selected.
    private var hasSelection: Bool { draft.steps.contains { $0.id == selection } }

    /// Whether a step can be removed: a plan keeps at least one.
    private var canRemove: Bool { draft.steps.count > 1 }

    private func title(of step: PracticeStep) -> String {
        let kind = names.title(ofAdding: step, to: draft.steps)
        return names.detail(ofAdding: step, to: draft.steps).map { "\(kind): \($0)" } ?? kind
    }

    /// Whether a step is selected that has room to move by `offset`.
    private func canMoveSelection(by offset: Int) -> Bool {
        guard let index = draft.steps.firstIndex(where: { $0.id == selection }) else {
            return false
        }
        return draft.steps.indices.contains(index + offset)
    }

    private func moveSelection(by offset: Int) {
        guard let selection else { return }
        move(selection, by: offset)
    }

    private func setMinutes(_ minutes: Int, of id: PlannedStep.ID) {
        do { try draft.setMinutes(minutes, of: id) } catch { Self.nothingToDo(error) }
    }

    /// Adds `step` at the end, selected: a rest for five minutes, the rest
    /// for two.
    private func add(_ step: PracticeStep) {
        do {
            selection = try draft.add(step, minutes: step.kind == .rest ? 5 : 2)
        } catch { Self.nothingToDo(error) }
    }

    /// A drag in the list: one step to before `destination`.
    private func move(_ source: IndexSet, to destination: Int) {
        guard let index = source.first else { return }
        let offset = destination > index ? destination - index - 1 : destination - index
        move(draft.steps[index].id, by: offset)
    }

    private func move(_ id: PlannedStep.ID, by offset: Int) {
        do { try draft.move(id, by: offset) } catch { Self.nothingToDo(error) }
    }

    private func removeSelection() {
        if let selection { remove(selection) }
    }

    /// Removes the step `id`. When it was selected, the step that took its
    /// place is, as in a Mac list, so Delete again removes the next.
    private func remove(_ id: PlannedStep.ID) {
        guard let index = draft.steps.firstIndex(where: { $0.id == id }) else { return }
        do {
            try draft.remove(id)
            if selection == id { selection = draft.steps[min(index, draft.steps.count - 1)].id }
        } catch { Self.nothingToDo(error) }
    }

    /// What an edit that failed needs: nothing. The sheet offers only edits
    /// that can be made: minutes within the stepper's range, and none for
    /// Tune, which isn't timed; Remove Step off for the last step; moves
    /// within the list. What can still fail is moving a selected step that
    /// has since been removed, and there is nothing to move.
    private static func nothingToDo(_ error: PlanDraft.EditError) {
        switch error {
        case .noSuchStep, .minutesOutOfRange, .lastStep, .notTimed: break
        }
    }
}

#Preview("A 30-minute plan") {
    editPlanPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .preset(30),
            song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes]))
}

#Preview("A 30-minute plan, in a short window") {
    editPlanPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .preset(30),
            song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes]),
        height: 577)
}

#Preview("A step selected, to move") {
    let model = TodayModel.preview(
        PreviewLibrary.practiced(), length: .preset(30),
        song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes])
    return editPlanPreview(model, selecting: .chordChanges)
}

#Preview("Five minutes of drills") {
    editPlanPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .preset(5), drills: [.warmUp, .scale]))
}

#Preview("Two hours, the first sitting") {
    editPlanPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .other(120),
            song: PreviewLibrary.longTitleSong, drills: [.warmUp, .scale, .changes]))
}

/// Edit Plan on `model`'s plan, its first step of `kind` selected, or
/// Today's sentence when there is none: as tall as it would be, or
/// `height` tall, as a short window leaves it.
@MainActor
private func editPlanPreview(
    _ model: TodayModel, selecting kind: StepKind? = nil, height: CGFloat? = nil
) -> some View {
    Group {
        if let draft = model.draft {
            EditPlanSheet(
                draft: draft, offered: model.offeredSteps,
                names: StepNames(
                    targets: model.targets(songs: PreviewLibrary.songs),
                    songs: PreviewLibrary.songs),
                title: model.planTitle, selected: draft.steps.first { $0.kind == kind }?.id,
                done: { _ in })
        } else if case .waiting(let why) = model.plan {
            Text(why.sentence).padding()
        }
    }
    .frame(height: height)
    .fixedSize(horizontal: false, vertical: height == nil)
}
