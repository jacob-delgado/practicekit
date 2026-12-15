# Backup (`Sources/Backup/`)

One file (`LibraryBackup`, `.practicekitbackup`) that holds what a person
has made with their library, for a new Mac or after a bad update. The
package's `CLAUDE.md` still applies; this says what a backup carries, how
each part comes back, and what to touch to add to it.

## What it carries, and how each part comes back

A restore never takes away or overwrites what is already here: what the
library and journal have is as new as the backup's, or newer.

| Content | Made in | Restored in | Merge |
| --- | --- | --- | --- |
| A song's files | `LibraryBackup.init`, from `songTextFiles` (text, each with the words the save panel says it holds: `whatEachSongCarries`) and `songDataFileNames` (as they came: the tab) | `LibraryBackup.restore` | written only where missing; a name not in those lists is dropped, as a backup is a file from anywhere |
| Journal records | `Journal.archive()` (`Journal/Archive/Journal+Archive.swift`), into `JournalArchive` | `Journal.restore` (`JournalRestore.swift`, `ArchivedReplies.swift`) | most are added by identity; of a song's place and a reviewer's item both have, the later copy stands (`restoreSongs`, `restoreReplies`), and one unchanged keeps the answer given here |
| Replies sent, and as written since | `ReplyDrafts.allKept` (Reports), as bytes; one unread is left out and said (`unreadReplies`) | `ReplyDrafts.restore`, from `LibraryBackup.restore` | written only where missing, a set-aside one as it is; a version-2 backup's text read as bytes |
| Rigs (an app setting) | the app passes them in (`BackupActions.backUp`) | `RigStore.restore`, by the app after `LibraryBackup.restore` | added for people with none here |

Never in it: the separated tracks and mixes, made again from the songs,
and the recordings, too large for it. The save panel and the restore's
alert say so, and to copy the library folder for those.

## A restore is all of the journal or none

`LibraryBackup.restore` refuses, before writing anything, a backup whose
format or whose journal's is newer than this app's (`.newerVersion`) and
one naming a song outside the library (`.songOutsideLibrary`). It
restores the journal first, inside `Journal.atomically`, so a failure
part way undoes the journal's inserts, then the song files, then the
replies; any write that fails is `.notWritten`, which the alert never
words as a damaged file. Files written before a failure stay: restoring
again finishes, as it changes nothing already there.

## Two versions, raised by one rule

- `LibraryBackup.currentVersion`: the file around the journal: the song
  files it carries, rigs, replies. `LibraryBackup.read` reads the
  version alone first, so a newer format whose shape changed is refused
  as newer, never called no backup.
- `JournalArchive.currentVersion`: the journal's records.

Raise the one whose content changed **whenever an older app would drop
or misread something in it**: a new kind of content, a field it would
skip, a field whose meaning changed. The older app then refuses the
backup instead of restoring part of it and saying "Backup Restored".
(The quiz, setlists and other early additions came before this rule and
weren't raised.) Write the reason beside the version, as each one has.
A backup in an older format restores as its content means now
(`JournalArchive.restorable`).

## To add backup content

1. **Choose its kind** from the table, and raise the version above.
2. **A song file**: its name and the words for what it holds in
   `songTextFiles`, or its name in `songDataFileNames` when it isn't
   text. The save panel's sentence follows from them.
3. **A journal record**: a record struct in `JournalArchive` (or
   `ArchivedReplies.swift` for a reply's), an optional `saved…` property
   with a getter that reads nil as empty (an older backup has none), its
   case in `CodingKeys`, its term in `recordCount`, its step in
   `Journal.archive()`, and a restore step with its merge rule.
4. **A top-level field** of `LibraryBackup`: an optional `saved…`
   property and its case in `CodingKeys`, as `rigs` and `replies` have.
5. **Every explicit `CodingKeys` is a trap**: a property left out of it
   compiles and is never written, so the backup lacks it without a word.
   `aFullJournalsArchiveWritesEveryField` and
   `aFullBackupWritesEveryField` find one, but only for content their
   fixtures hold: add the new content to `JournalArchiveTests.fullJournal()`
   (and its count in `aBackupRestoredIntoAnEmptyJournalHoldsEverything`)
   or to the full backup's arrange.
6. **The words**: the save panel's list and the restore's alert
   (`App/Sources/Library/BackupActions.swift`), and `docs/design.md`'s and
   ARCHITECTURE.md's backup paragraphs.
