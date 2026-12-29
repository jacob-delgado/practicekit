import SwiftData

/// A row that links to the person whose it is, one way. A write that adds
/// one for someone being removed is refused
/// (``Journal/Failure/personBeingRemoved``). Only the row's own link is
/// read: a parent's link, read through a model a refused save rolled
/// back, can't be, so a row added under a parent isn't checked; none
/// can be, as the switch away from someone before their removal begins
/// ends whatever of theirs held a parent.
protocol PersonsRow: PersistentModel {
    /// Whose row it is.
    var person: Person { get }
}

extension CardReview: PersonsRow {}
extension ChangeDrill: PersonsRow {}
extension Goal: PersonsRow {}
extension LessonDay: PersonsRow {}
extension PedalAssignment: PersonsRow {}
extension PersonPreferences: PersonsRow {}
extension PlayTime: PersonsRow {}
extension PracticeSession: PersonsRow {}
extension QuizDay: PersonsRow {}
extension QuizQuestionSummary: PersonsRow {}
extension ReportComment: PersonsRow {}
extension ReportSuggestion: PersonsRow {}
extension SavedRig: PersonsRow {}
extension ScaleProgress: PersonsRow {}
extension SectionDaySummary: PersonsRow {}
extension Setlist: PersonsRow {}
extension SongDaySummary: PersonsRow {}
extension SongProgress: PersonsRow {}
extension SongSetup: PersonsRow {}
extension TakeRecord: PersonsRow {}
extension TakenBackReplyItem: PersonsRow {}
extension TheoryLessonDone: PersonsRow {}
