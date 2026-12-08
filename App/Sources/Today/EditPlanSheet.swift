import Practice
import SwiftUI

/// Changing the plan before it starts (docs/design.md, *Today*): each
/// step's minutes, its place, and which steps there are; the total follows.
/// Done keeps the changes, Cancel drops them, and Reset to Suggested goes
/// back to the plan as suggested.
struct EditPlanSheet: View {
    /// What can be added: the chosen items and the method's steps.
    let offered: [PracticeStep]
    /// What a step works on, in words.
    let detail: (PracticeStep) -> String?
    /// The plan as edited, or nil when cancelled.
    let done: (PlanDraft?) -> Void
    @State private var draft: PlanDraft
    @State private var selection: PlannedStep.ID?

    init(
        draft: PlanDraft, offered: [PracticeStep], detail: @escaping (PracticeStep) -> String?,
        done: @escaping (PlanDraft?) -> Void
    ) {
        _draft = State(initialValue: draft)
        self.offered = offered
        self.detail = detail
        self.done = done
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit Plan").font(.title2.weight(.semibold))
            Text("Your \(draft.totalMinutes)-minute plan")
                .font(.headline).monospacedDigit()
                .accessibilityAddTraits(.updatesFrequently)
            if isTooShort {
                Text("A session is at least \(SessionPlan.shortest) minutes.")
                    .foregroundStyle(.secondary)
            }
            List(selection: $selection) {
                ForEach(draft.steps) { step in
                    // In a stack of its own: a preview crashes in SwiftUI's
                    // list when a row's type is an opaque view declared in
                    // the file it previews (App/CLAUDE.md, Previews).
                    HStack { row(step) }.tag(step.id)
                }
                .onMove(perform: move)
            }
            .accessibilityLabel("Steps")
            .frame(minHeight: 240)
            adding
            controls
        }
        .padding(20)
        .frame(width: 540)
    }

    private func row(_ step: PlannedStep) -> some View {
        let title = step.kind.title
        let isFirst = draft.steps.first?.id == step.id
        let isLast = draft.steps.last?.id == step.id
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail = detail(step.step) {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Stepper(
                value: Binding(
                    get: { step.minutes },
                    set: { setMinutes($0, of: step.id) }),
                in: PlanDraft.minutesPerStep
            ) {
                Text("\(step.minutes) min").monospacedDigit()
            }
            .fixedSize()
            .accessibilityLabel("\(title) minutes")
            .accessibilityValue("\(step.minutes) minutes")
            Button("Move \(title) Up", systemImage: "chevron.up") {
                move(step.id, by: -1)
            }
            .disabled(isFirst)
            Button("Move \(title) Down", systemImage: "chevron.down") {
                move(step.id, by: 1)
            }
            .disabled(isLast)
            Button("Remove \(title)", systemImage: "minus.circle") {
                remove(step.id)
            }
            .disabled(draft.steps.count == 1)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private var controls: some View {
        HStack {
            Button("Reset to Suggested") { draft.reset() }
                .disabled(!draft.isEdited)
            // The selected step moves with ⌥⌘↑ and ⌥⌘↓.
            Button("Move Up") { moveSelection(by: -1) }
                .keyboardShortcut(.upArrow, modifiers: [.option, .command])
                .disabled(selection == nil)
            Button("Move Down") { moveSelection(by: 1) }
                .keyboardShortcut(.downArrow, modifiers: [.option, .command])
                .disabled(selection == nil)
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
                columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)],
                alignment: .leading, spacing: 6
            ) {
                ForEach(Array(offered.enumerated()), id: \.offset) { _, step in
                    Button {
                        add(step)
                    } label: {
                        Label(step.kind.title, systemImage: "plus")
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

    private func title(of step: PracticeStep) -> String {
        let kind = step.kind.title
        return detail(step).map { "\(kind): \($0)" } ?? kind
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

    private func remove(_ id: PlannedStep.ID) {
        do { try draft.remove(id) } catch { Self.nothingToDo(error) }
    }

    /// What an edit that failed needs: nothing. The sheet offers only edits
    /// that can be made: minutes within the stepper's range, Remove off for
    /// the last step, moves within the list. What can still fail is moving
    /// a selected step that has since been removed, and there is nothing to
    /// move.
    private static func nothingToDo(_ error: PlanDraft.EditError) {
        switch error {
        case .noSuchStep, .minutesOutOfRange, .lastStep: break
        }
    }
}

#Preview("A 30-minute plan") {
    editPlanPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .preset(30),
            song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes]))
}

#Preview("Two hours, with breaks") {
    editPlanPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .other(120),
            song: PreviewLibrary.longTitleSong, drills: [.warmUp, .scale, .changes]))
}

/// Edit Plan on `model`'s plan, or Today's sentence when there is none.
@MainActor
private func editPlanPreview(_ model: TodayModel) -> some View {
    Group {
        if let draft = model.draft {
            EditPlanSheet(
                draft: draft, offered: model.offeredSteps,
                detail: { step in
                    step.detail(
                        targets: model.targets(songs: PreviewLibrary.songs), on: .now,
                        songs: PreviewLibrary.songs)
                },
                done: { _ in })
        } else if case .waiting(let sentence) = model.planState {
            Text(sentence).padding()
        }
    }
}
