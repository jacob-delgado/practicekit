import AppKit
import Practice
import SwiftUI

extension FocusedValues {
    /// The session running in the window in front, for the Session menu.
    @Entry var session: SessionModel?
    /// Today in the window in front, for Edit Plan….
    @Entry var today: TodayModel?
    /// The Metronome window, when it's in front: its speed trainer takes
    /// Clean and Miss.
    @Entry var metronome: MetronomeModel?
    /// Today's lesson day, as the screen in front that shows it has it
    /// (Today or the Journal), for Mark Today as a Lesson Day.
    @Entry var lessonToday: LessonDayCommand?
    /// The day the Journal's calendar has the keyboard on, while it has
    /// it, which Session's Mark as Lesson Day marks in place of today.
    @Entry var calendarLessonDay: LessonDayCommand?
}

/// A day the Session menu marks or unmarks as a lesson day: whether it
/// is one, and the way to change it, from the screen in front, which
/// shows the change.
struct LessonDayCommand {
    /// The start of the day.
    let day: Date
    let isLesson: Bool
    let toggle: () -> Void

    /// "Mark Today as a Lesson Day", or for another day "Unmark Dec 12
    /// as a Lesson Day", "Mark Dec 12, 2025 as a Lesson Day" in another
    /// year.
    var title: String {
        "\(isLesson ? "Unmark" : "Mark") \(name) as a Lesson Day"
    }

    /// The day as the title names it: "Today", "Dec 12", or "Dec 12,
    /// 2025" in another year than this one.
    private var name: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        let isThisYear = calendar.isDate(day, equalTo: .now, toGranularity: .year)
        return isThisYear
            ? day.formatted(.dateTime.month(.abbreviated).day())
            : day.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// Whether it can change: a day to come can't be marked, as no lesson
    /// was had yet, though one marked can be unmarked.
    var canChange: Bool { isLesson || day <= Calendar.current.startOfDay(for: .now) }
}

/// The Session menu: Clean and Miss on Return and Delete, so a page-turner
/// pedal can send them, and the step and timer controls (HIG: every shortcut
/// in the menu bar). With the Metronome in front, Clean and Miss go to its
/// speed trainer.
struct SessionCommands: Commands {
    @FocusedValue(\.session) private var session
    @FocusedValue(\.player) private var player
    @FocusedValue(\.today) private var today
    @FocusedValue(\.metronome) private var metronome
    @FocusedValue(\.lessonToday) private var lessonToday
    @FocusedValue(\.calendarLessonDay) private var calendarLessonDay

    /// Whether Today shows a sheet, which a command opening another waits
    /// for.
    private var todayShowsASheet: Bool { today?.sheet != nil }

    var body: some Commands {
        CommandMenu("Session") {
            // Before a session: change the plan before approving it. Today
            // shows one sheet at a time, so these wait for an open one.
            Button("Edit Plan…") { SheetInFront.unlessShowing { today?.editPlan() } }
                .disabled(today?.draft == nil || todayShowsASheet || session != nil || sheetShows)
            // A long day: as one sitting, or as two again.
            Button("Plan as \((today?.daySittings?.other ?? .one).label)") {
                today?.daySittings = today?.daySittings?.other
            }
            .disabled(
                today?.daySittings == nil || today?.draft == nil || todayShowsASheet
                    || session != nil)
            // The Journal calendar's day while it has the keyboard, else
            // today.
            let lessonDay = calendarLessonDay ?? lessonToday
            Button(lessonDay?.title ?? "Mark Today as a Lesson Day") { lessonDay?.toggle() }
                // It changes Today's week, which a sheet on Today hides.
                .disabled(lessonDay?.canChange != true || todayShowsASheet)
            Divider()
            // The step's own, in a session; else Today's.
            Button("Choose Scale…") {
                SheetInFront.unlessShowing {
                    if let session {
                        session.stepScales?.isChoosing = true
                    } else {
                        today?.open(.chooseScale)
                    }
                }
            }
            .disabled(
                (session.map { !$0.canChooseScale } ?? (today == nil || todayShowsASheet))
                    || sheetShows)
            Button("Choose Changes…") {
                SheetInFront.unlessShowing {
                    if let session {
                        session.isChoosingChanges = true
                    } else {
                        today?.open(.chooseChords)
                    }
                }
            }
            .disabled(
                (session.map { !$0.canChooseChanges } ?? (today == nil || todayShowsASheet))
                    || sheetShows)
            // A long day's step on the part missed most.
            Button("Choose Part…") { SheetInFront.unlessShowing { session?.openChoosePart() } }
                .disabled(session?.canChoosePart != true || sheetShows)
            Divider()
            Toggle(
                "Record This Run for Your Teacher",
                isOn: Binding(
                    get: { player?.playback.isForTheRun == true },
                    set: { player?.armTheRun($0) })
            )
            .disabled(!canRecordTheRun || player?.isRecording == true)
            Button(session?.markTitle(.clean) ?? "Clean") {
                guard !Self.isSheetInFront else { return }
                if let session { session.record(.clean) } else { metronome?.clean() }
            }
            .keyboardShortcut(.return, modifiers: [])
            .disabled(!canMark(.clean))
            Button(session?.markTitle(.miss) ?? "Miss") {
                guard !Self.isSheetInFront else { return }
                if let session { session.record(.miss) } else { metronome?.miss() }
            }
            .keyboardShortcut(.delete, modifiers: [])
            .disabled(!canMark(.miss))
            if let session, !session.partsAsked.isEmpty {
                slippedIn(session)
            }
            Divider()
            // Dimmed while a field types, where ⌘← and ⌘→ move its caret,
            // as a minute drill's count is typed beside the step.
            let typing = TextFieldTyping.shared.isTyping
            Button("Previous Step") { session?.previous() }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(typing || session?.canGoBack != true)
            Button("Next Step") { session?.next() }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(typing || session?.canGoForward != true)
            Button(session?.isPaused == true ? "Resume Session" : "Pause Session") {
                session?.togglePause()
            }
            .keyboardShortcut("p", modifiers: [.command, .option])
            .disabled(session == nil)
            Button(session?.isFocused == true ? "Leave Focus" : "Focus") {
                session?.isFocused.toggle()
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
            .disabled(session == nil)
            Divider()
            Button("Finish and Save") { session?.finish() }
                .disabled(session?.isOnLastStep != true || session?.isEnded != false)
            // ⌘. asks, and ⌘. again while asking keeps practicing: the menu's
            // shortcut reaches it before the question can. In another sheet
            // (Export, Tuning…), ⌘. is that sheet's Cancel, as everywhere.
            Button(session?.isAskingToStop == true ? "Keep Practicing" : "Stop Session…") {
                if session?.isAskingToStop == true {
                    session?.cancelStop()
                } else if let sheet = NSApp.keyWindow, sheet.sheetParent != nil {
                    sheet.cancelOperation(nil)
                } else {
                    session?.askToStop()
                }
            }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(session == nil || session?.isEnded == true)
        }
    }

    /// Whether a sheet (Song Tempo, Tuning…) is in front. Its Return and
    /// Delete are its own: one with no use for Delete passes the key on to
    /// this menu, which mustn't count a miss behind it.
    private static var isSheetInFront: Bool { SheetInFront.isShowingNow }

    /// Whether the window in front shows a sheet, which dims a command
    /// that would show another (``SheetInFront``).
    private var sheetShows: Bool { SheetInFront.shared.isShowing }

    /// Whether the run in front can be recorded for the teacher.
    private var canRecordTheRun: Bool {
        guard let session, let player else { return false }
        return session.canRecordTheRun(on: player)
    }

    /// Whether `rep`'s key counts: in a session, marking a run or answering
    /// a review's question, or with the Metronome in front and its speed
    /// trainer clicking.
    private func canMark(_ rep: Rep) -> Bool {
        if let session { return session.canMark(rep) }
        return metronome?.canRecordRun == true
    }

    /// The parts a review's missed run asks it slipped in, the first nine
    /// on the number keys, for a hand that stays on the guitar's neck.
    private func slippedIn(_ session: SessionModel) -> some View {
        let parts = session.partsAsked
        return Section("Slipped In") {
            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                Button(part.name) {
                    guard !Self.isSheetInFront else { return }
                    session.runThroughSlipped(in: part)
                }
                .keyboardShortcut(
                    index < 9
                        ? KeyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [])
                        : nil
                )
                .disabled(!session.canMark(.miss))
            }
        }
    }
}
