import AppKit
import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary

/// Marking a run, or answering what a review's run through asks: the
/// run recorded in the step, in the journal and in what the coach says
/// of it. How the first run went, where a pass leaves the tempo and the
/// scale's runs from memory are this folder's other files.
extension SessionModel {
    /// Whether a rep can be counted now: running, on a step that counts
    /// them, whose song can play.
    var canRecordRep: Bool { run.canRecordRep && !stepSongBlocksRuns }

    /// Whether what the step's run is played to counts in: the player
    /// showing its song, as Play or Record count the song in, or the
    /// click, in the count-in its step's own start or a lead-in began
    /// (``StepClick/isCountingIn``). No run is marked then
    /// (``SessionRun/CountIn``).
    var stepCountIn: SessionRun.CountIn {
        stepPlayer?.isCountingIn == true || stepClick.isCountingIn ? .underWay : .notUnderWay
    }

    /// Records a rep in the current step, however it was asked for (a
    /// button, a key or a pedal); asked how a review's missed run ended,
    /// the mark is the answer.
    func record(_ rep: Rep) {
        // A held key repeats far faster than anyone marks a run, or answers
        // a question: only a press counts.
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        if coachStage.keys.answerAQuestion { return answerRunThrough(with: rep) }
        mark(rep)
        noteQuestion()
    }

    /// Gives the review's run through `answer`, over what it played as
    /// it was marked, and keeps it as answered
    /// (SessionModel+Review.swift); refused, nothing changes.
    func answer(_ answer: RunThroughAnswer) {
        do throws(SessionRun.Failure) {
            switch answer {
            case .ended(let miss):
                try run.answerRunThrough(miss)
            case .slipped(let part):
                try run.runThroughSlipped(in: part)
            }
        } catch {
            return Self.nothingToDo(error)
        }
        Self.announce(runThroughSaid(keyBack: nil))
        noteQuestion()
        keepRunThrough()
    }

    /// Records a rep in the current step; nothing while paused or ended,
    /// in a count-in, on a step that counts none or takes no more, as a
    /// scale played freely, or on a song that can't play.
    private func mark(_ rep: Rep) {
        guard !stepSongBlocksRuns else { return }
        if markFromMemory(rep) { return }
        // Read before the mark moves the coach on: what is said names the
        // run by the stage it was marked in. A scale played freely, after
        // its run from memory, takes none.
        let marked = coachStage
        guard marked.keys == .markARun else { return }
        // Refused (paused, or in the count-in, and pressed by a pedal,
        // say), a run leaves what was played since the last for the next
        // to cover.
        let countIn = stepCountIn
        guard run.canRecordRep(countIn: countIn) else { return }
        let step = record.orderedSteps[run.index]
        let played = takePlayed(forRun: rep)
        let recorded: RepCoach.Recorded
        do {
            recorded = try run.record(
                rep, over: played.covering, runningThrough: runThroughPlaying, countIn: countIn)
        } catch {
            return Self.nothingToDo(error)
        }
        stepPlayer?.runMarked()
        // A set-up is for the run after it: the cold run, a review's run
        // through, the once more.
        let keyBack = dropTheTestSetUp(onStep: run.index, as: .runPlayed)
        if played.covering != .wholeSong { hasPlayedALoop = true }
        let tempo = run.step.kind.repTempo(songBPM: played.tempoBPM, clickBPM: clickBPM)
        // A song's run keeps its share of full speed, so a correction
        // saved before Try Again saves it reads it anew, as the rest.
        let kept = played.repTempo(in: run.step.kind, clickBPM: clickBPM)
        tempoHeard.repMarked()
        let date = Date.now
        problems.attempt(.notSaved("your rep")) { [journal] in
            try journal.recordRep(
                clean: rep == .clean, coldRun: recorded.wasColdRun, tempo: kept,
                guitar: played.guitar, keyShiftSemitones: played.keyOffTheBands.semitones,
                covering: played.coverage,
                over: played.covering.loop, in: step, at: date)
        }
        if run.step.kind == .scale { stepScales?.record(rep, tempoBPM: tempo, at: date) }
        // Only a step that plays the song has a first run.
        if recorded.wasFirstRun { noteFirstRun(played: played, at: tempo, on: date) }
        // One announcement, as two in a row cut each other off: the mark
        // and the count it leaves, or the line shown in its place, then
        // what it brings; a run through says Key's return with what it
        // asks next.
        let count = coach.count(after: recorded)
        Self.announce(
            [
                marked.markSaid(rep, count: count),
                count == .inTheLineShown ? onceMoreAsked : nil,
                recorded.wasColdRun ? coldRunMilestoneSaid : nil,
                recorded.run == .runThrough ? runThroughSaid(keyBack: keyBack) : keyBack,
            ].compactMap(\.self).joined(separator: " "))
        keepReviewRun(recorded.run)
        if recorded.broughtHelp { noteHelpShown() }
        if rep == .clean, run.coach.hasPassed { noteLadder() }
    }

    /// Keeps how the step's first run was played, at `tempo` on `date`,
    /// to compare the runs after it with.
    private func noteFirstRun(played: HowPlayed, at tempo: Int?, on date: Date) {
        firstRuns[run.index] = FirstRun(
            played: HowPlayed(
                tempoBPM: tempo, fullSpeedBPM: played.fullSpeedBPM,
                tempoCertainty: played.tempoCertainty, guitar: played.guitar,
                keyShift: played.keyShift, bandsKey: played.bandsKey, covering: played.covering,
                backing: played.backing),
            at: date)
    }
}
