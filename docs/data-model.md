# The journal's data model

The journal keeps each person's practice in one SwiftData store. Its shape,
every model with its columns, relationships, indexes, owner and delete
rules, is listed in
[`journal.shape.txt`](../Packages/PracticeKit/Tests/JournalTests/Shape/journal.shape.txt),
which `just journal-shape` writes from `Journal.schema`. That listing is the
only place keys, owners, relationships and indexes are written down; this
document links to it and never restates them, so the two can't drift.

This document holds what an audit needs that the listing can't say: why
each model exists, the columns that only mean something together, the
copies kept as facts, the rules a journal keeps, the files beside the store
and the plan for a second context. docs/design.md, *Data model*, says what
the journal keeps in the product's words.

## How the shape changes

- **One schema, no migrations, before 1.0.** `Journal.schema` names every
  model, and a store holds exactly that shape. PracticeKit has no backward
  compatibility before 1.0: until then a journal of another shape is never
  migrated, but set aside (*Files beside the store*).
- **The listing shows every change** as its diff. After changing a model,
  run `just journal-shape` and commit the listing with the change;
  `JournalShapeTests` fails until it matches.
- **The fingerprint** is the SHA-256 of the listing's layout lines: each
  model, its indexes, its relationships and its columns. It skips the
  notes, lines that begin with `--` (a model's owner, a relationship's
  delete rule), and the `enum` lines that list a stored enum's raw values.
  A note corrected, a delete rule changed or a raw value added changes
  nothing a store holds, so none of them may set a journal aside.
- **Before 1.0, `Journal.schemaVersion` goes up by one** when the
  fingerprint changes, or when a stored enum loses or renames a raw value,
  which a store still holding the old value couldn't read.
- **Each version is recorded**, in
  [`journal.versions.txt`](../Packages/PracticeKit/Tests/JournalTests/Shape/journal.versions.txt)
  beside the listing: its fingerprint and its stored enums' raw values.
  `just journal-shape` appends an entry when the version is raised, and
  otherwise rewrites the newest: on a branch it follows the code, as its
  version hasn't shipped. `JournalShapeTests` fails, saying what to do,
  until the newest entry is `Journal.schemaVersion`'s, with the listing's
  fingerprint and raw values, and each version follows the one before by
  one.
- **A version on main is frozen.** A version lands when it reaches main;
  then `scripts/check-journal-versions.sh` (`just lint`, and CI against
  the pull request's base) refuses any change to its entry but a raw
  value added. Before 1.0, a layout changed, or a raw value removed or
  renamed, at a version on main needs a new version: raise
  `Journal.schemaVersion`, put back the entry main has, then run `just
  journal-shape`.
- **An index reaches only a new store.** SwiftData never adds an index to a
  store that exists, nor drops one, so a new index is a change of layout.
- **At 1.0 a migration replaces setting a journal aside.** The schema
  becomes versioned, with a migration plan holding every released
  version, and an open migrates a journal of an earlier released version
  rather than set it aside. Until issue #625 builds it, the rules after
  1.0 below can't be followed: a column added now raises the version and
  sets every journal aside.
- **After 1.0 the journal only grows** (decided 2026-12-26). Every change
  to stored data that is planned lands before 1.0. After it, a change
  nobody foresaw may add a model, or a column that is optional or has a
  default, through SwiftData's lightweight migration stage, tested from
  every released version's journal:
  - nothing is renamed, split, moved or removed before 2.0, and no column
    changes its type, whether it is optional, or what it means;
  - an added column's nil or default is true of every row written before
    it (a rep's `isOnceMore = false` is; a new `usedCapo = false` wouldn't
    be, for reps no one was asked about), and the default is on the
    property's declaration, where the schema has it;
  - a link added to a released model is optional: its older rows have
    nothing to point to;
  - every index a released model's reads need lands before 1.0, as an
    index reaches only a new store, and no `#Unique` is ever added to a
    released model: a store holding duplicates would fail to open;
  - going back to an earlier build isn't supported, for now (decided
    2026-12-27; #625 may revisit this). A stored enum's new raw value
    doesn't raise `Journal.schemaVersion`, so an older build checks every
    stored enum's column as it opens a journal another build kept last,
    and refuses one holding a value it has no case for as a newer
    PracticeKit's, offering Check for Updates rather than Start Over. The quiz's topics and ranks
    (`QuizAnswer.rank`, `QuizDayStanding`'s `best` and `topicValue`) are
    the exception: its bank tunes them between versions, so its folds read
    one they don't name, and the rebuild writes a standing's afresh.

  So a design made now leaves room to grow that way: a new feature's
  facts go in a model of their own, with the natural key they depend
  on, rather than columns on a busy one, a
  choice is a stored enum (a raw value added changes nothing a store
  holds), and no column holds a `Codable` struct whose fields may
  change.

### Where a new fact goes

The journal is in third normal form, and each change keeps it there:

- **A column goes on the model whose whole natural key it depends on**,
  or on a model of its own with the same natural key, which after 1.0 is
  preferred for a new feature's facts. A fact of a person and a song goes
  where those two are the key, never on a model keyed by more or by less.
  When no model has its key, the fact gets a model of its own, with its
  natural key in the invariant check (*Rules a journal keeps*).
- **A row with no natural key is one event** (a rep, a session, a help
  shown, keyed by its `id`): a column on it is a fact of that event
  alone, and a fact of anything else goes where that thing is the key.
- **Nothing but the key.** No column copies or works out a value from
  other columns of its own row, or from a row a link away, or several:
  it is read through the links, or computed as it is read. A rep's
  person and day are its session's, reached through its step. A discriminator kept beside the columns it
  selects (`RepRecord.coverageValue`, `Goal.itemKindValue`) is held to
  them by a face (*Faces*).
- **A list is rows of a child model,** never one column holding several
  values.
- **The two exceptions are named:** a kept fact, a value as it was when
  its row was written (*Kept facts*), and a derived copy, kept current by
  its one fold (*Derived data*). A new one gets a row in that section's
  table, saying why.

## Models

### `Person`

Someone who practices or teaches on this Mac. Each person's practice is
their own, and nothing of one person's points at another's; the library of
songs is shared. Their sessions, songs' progress, play time, change
drills, setlists, song setups, preferences, rigs, pedals, takes, goals, card reviews, quiz days,
scale progress, lesson days, Theory lessons done, reviewers' replies, and what
is derived of
them (day summaries, quiz questions' latest answers) link to them one
way, with no relationship back, and are found by a predicate on that
link.
`Journal.oneWayLinks` lists each such link once.

Removing a person is two steps. `beginRemoving(_:)` writes a
`RemovedPerson`, and from that save on they are left out of `people()`
and a write that adds a row of theirs is refused
(`Failure.personBeingRemoved`), as is one that changes their setup of a
song or keeps a take of theirs. Whether a take of theirs plays along,
and its delete, aren't refused: the removal deletes the row anyway, and
a delete refused would put its recording back after the removal had
deleted their folder, leaving a file no one is listed for.
`continueRemoval()` then deletes their
rows link by link in `oneWayLinks`' order, one `delete(model:where:)` for
a kind, saved on its own, yielding between statements so no other write
waits long: sessions a quarter at a time, goals, play time and quiz days
a year at a time, each range the one of the oldest row left, and card
reviews fifty at a time, each split kind ended by one statement on the
person alone. A count of each kind, finding none left, comes in the same
write as the person's own delete. Each statement takes each row's own
children with it, so a removal cut short leaves a smaller journal that
holds together, and the next open carries it on.

What they let PracticeKit look up online for their songs (cover art,
lyrics) is kept on them: each off until they say yes, and no choice at all
until they are asked.

It keeps the fingerprint of the folds its derived rows were built with
(`derivedFactsFingerprint`, *Derived data* below): `addPerson` keeps the
current one, and a person whose fingerprint differs reads nothing
derived until their rows are rebuilt.

A long day's second sitting waiting for them is kept on them too: the
day it waits on (`secondSittingDayValue`, a `DayNumber`) and the minutes
of the day it is the second sitting of (`secondSittingMinutes`), both or
neither. One at most, as Today only takes up the one waiting today;
kept in the journal, it waits through a quit in the long break between
the day's sittings, and goes with them (`keepSecondSitting`,
`forgetSecondSitting`). It is a fact of the person's day, not of their
practice, so no report carries it.

### `RemovedPerson`

Someone removed, by their ID, their name, and when their removal began:
the Mac's record, like `Person`. While a `Person` of that ID is still
there, the removal hasn't finished, and the next open carries it on. It
stays once the removal ends, the one place the journal keeps who they
were: `removedPeople()` reads each, in the order they went, for the
sweep of their takes' files from the songs' folders, which deletes
only what they recorded until then, and names them where a song's
couldn't be deleted. Their name goes once the sweep has deleted every
take of theirs (`forgetName(ofRemoved:)`), as it is kept only to say
whose takes couldn't be: one found after, in a song put back from the
Trash, is said as a person removed's, unnamed.

### `SavedRig`

One of a person's four rigs on Play, A to D (`slotValue`, a `RigSlot`'s
raw value), as they set it: its name, each pedal's switch and knobs,
the amp's knobs, the cabinet (`cabinetValue`, a `Rig.Cabinet`'s raw
value) and the guitar's volume, a column each. Someone who never
changed a rig has none and plays the starters (`Rig.starters`); their
first change of any rig keeps all four, the other three as the
starters, so a person has none or one of each (`rigs(of:)`,
`updateRig(in:of:with:)`). A change writes only the settings it
changed (`RigEdit`), so two windows turning different knobs of one rig
both keep theirs. The four starters are the defaults, so a later build
that changes a starter leaves a rig kept as it was set. They go with
the person.

### `PedalAssignment`

What one of a person's pedals does: an action (`actionValue`, a
`ControlAction`'s raw value) and the press that does it
(`triggerKindValue`): a MIDI message, a note, a control change or a
program change, by its channel and number (`midiChannel`,
`midiNumber`), or a page turner's key, by its code (`keyCode`). A press
does one action and an action answers to one press, so assigning
either takes it from where it was (`pedals(of:)`,
`assign(_:to:for:)`, `unassign(_:for:)`). A key's name isn't kept: the
app reads it from the keyboard layout in use as it shows it, so a
change of layout names it anew. Someone who assigned none has none.
They go with the person.

### `PersonPreferences`

How a person set the app up, theirs alone rather than the Mac's: the
appearance (`appearanceValue`), the input that hears the guitar (below),
the step's chime, breaks in a long plan, opening on the tuner, the
song's volume, a loop's bar of clicks and rest, Play's looper and knobs,
the pitch of A, the Journal page's key and the Theory chapter Learn
opens on (`theoryViewValue`, nil for the one their path is in), a
column each, and the sound devices they chose, each a link to its
`SoundDeviceRecord`, nil for the Mac's own (`inputDevice`,
`outputDevice`). Someone who changed nothing has no row and reads the
defaults, `Person.Preferences()`, from which their first change makes
it. A change writes the field it changed into the row as it is kept
then, so two windows changing two fields keep both
(`preferences(of:)`, `updatePreferences(of:at:_:)`); a device is chosen
by its own write (`chooseSoundDevice(_:as:of:at:)`). `changedAt` is
when they last changed one. The guitar input is a kind
(`guitarInputKindValue`) and, for one input, its index from 0
(`guitarInputIndex`), nil for a stereo pedal's pair. It goes with the
person.

### `SoundDeviceRecord`

A sound device of this Mac's that someone chose, by Core Audio's UID
(`uid`), with the name and model UID it had when last chosen
(`name`, `modelUID`), so the app can say it while it isn't connected:
the Mac's record, as a person is, as the device is the Mac's hardware
and only the choice of it a person's. One row a device, however many
chose it; a choice renames it for everyone. It is kept only while a
choice names it: the write that takes its last choice away deletes it,
and so does the statement of a person's removal that deletes their
preferences, for a device only they chose, so a device named for its
owner ("Ana's headphones") goes with them, and a removal cut short
leaves none that no choice names.

### `PracticeSession`

One guided practice session: what was planned, when it ran, how it ended
(finished, stopped early, or interrupted: the app or window closed, the
person removed) and how it felt. How it ended is set exactly when its end
is. Its planned minutes are its timed steps', so tuning is left out of
them as of its practiced time, and the two compare (the Journal's "13 of
13 min planned", Session Saved, a report). It keeps the seconds it spent
paused and tuning, which the run measures: paused at each resume, tuning
at each move to another step, and both as it ends. A session ended as
the app opens, or finished without a run, keeps what was saved last, so
a Tune step it was left in adds none. Its practiced time is its time less
both, as tuning isn't practice: worked out, never stored, and so is every
streak, from its steps and reps. Only a session with practiced time in it
counts toward a practice day, so one that only tuned makes none. It keeps
the day it counts for, in the time zone it began in.

### `SessionStep`

One step of a session: its place, the step of the method it played (a
cold run, putting the song back together, a scale from memory: its kind
is worked out from that), the minutes it was planned for, and how long it
took with the pauses left out, which Progress counts as early, on time or
over. What it worked on is a part of the song (one way, to its
section), the scale, chord change or warm-up exercise (by its id in the
catalogs), or for a review the song, one way. Its words ("F major,
position 3") are composed from these as it is read, never stored.

### `RepRecord`

One try at an item: clean or not, at what tempo, whether it was the cold
run, and how it was played. Its tempo is what was played: in a step that
plays a song, its share of the song's full speed in whole BPM, as
shown (`songSpeed`, 0.75 for three quarters), which reads as a BPM at
the song's tempo now (`tempoBPM`), so correcting the song's tempo changes no rep and every
run on it reads anew; in any other step, the metronome's BPM
(`metronomeBPM`). Its face `tempo` (`RepTempo`) is one or the other, or
neither for a run with no tempo. It was played with the song's guitar part silent (the
person played it themselves) or heard, how far Key moved the song from
its recorded key (a run a half step up isn't the song in the band's key),
what it covered of the song (the whole song, a section, one way, a plain
loop, or the click alone) and the loop it was played over, in seconds of the song,
since a section's edges can move later and a plain loop has no other
record of where it was. A review's runs once more, after the part its run
through slipped in held, say so.

### `RunThroughRecord`

A review step's first rep, its run through: a review or a play-through,
of the whole song or one part, and how a run
that wasn't clean went (kept going or stopped, and the part it slipped
in); each part one way, to its section. Kept as soon as the run is rated, and again as each question about a
miss is answered. Its song is its step's, and when it was played its
rep's. A part removed in another window while nothing named it never
fails the save: a slip in it is kept without its part, and a run
through it isn't kept, as no part reads as the whole song (its rep
stays, over that passage).

### `SongDaySummary`

One song on one day a person practiced it or ran it through in an
ended session. It holds:

- the tempo held for five clean in a row, the fastest clean run, and the
  best clean run with the cold run included;
- the day's first cold run of the whole song (clean or not, guitar off,
  key shifted), and whether a cold run played only a part or a loop;
- whether a step passed;
- the last speed played.

All speeds are shares of full speed. Derived (*Derived data*); key:
person, song, day.

### `SectionDaySummary`

One section of a song on one day: the tempo held, the fastest clean run
and the best clean run, at least one of them. The section is named by
its identity, not linked, so derived rows never keep a section alive.
Derived (*Derived data*); key: person, song, section, day.

### `SongRecord`

One song of the library, by its `SongID`: the name of its folder,
`Songs/<SongID>/`. Every model that names a song links to its record one
way, so a song is named by its identity, never by a path that moving or
renaming its folder would change.

An import makes the record, `importing`, as it begins to move the song's
folder in (`begin(_:)`), and makes it `ready` once the folder is in
(`finish(_:)`); a scan that finds the folder of a record still importing,
begun before the scan, finishes it, as a crash between the two leaves it
(`syncSongs(_:scanStartedAt:)`). Move to Trash makes a ready record
`inTrash(at:)`, the state carrying where its folder went in the Trash
(kept as `trashedPath`, set and cleared only with the state), as does a
read of the library that finds in the Trash, under its own name, the
folder of a ready record the scan didn't find, unchanged since the scan
began, as a crash between a move and its note, or Finder's Move to
Trash, leaves it (`songsListed(among:scanStartedAt:findingInTheTrashBy:lookingInTheTrashBy:)`,
the app's Trash searched by `AppTrash.songFolders(of:)`), dated by when
the disk says the folder went there, or by the read on a disk that
keeps no such date; Put
Back, or a scan that finds the folder dragged back into `Songs/`, makes
it `ready` again, forgetting that path; the Trash's
section of the library lists only the songs whose folders the Trash
still holds (`LibrarySongs.inTrash`, through `TrashedSong.stillHeld`), so
one emptied from the Trash is history only, listed nowhere, and its
history keeps its title (`songTitles()`). A library's reload reads the
records once: the scan's `syncSongs` returns what it lists, names, offers
to add again and shows in the Trash, as each fetch of the records loads
their sections', chords' and lyrics' keys too.
A folder the scan finds with no record,
as after the journal started afresh, is named back, and Add Again makes
its record `ready` at once from what the folder holds
(`addAgain(_:tab:at:)`). Only a `ready` song is listed, named in
history or kept by any other write (`record(of:)` refuses the rest,
`Failure.songUnknown`), so a record importing is named by nothing. One
whose folder never moved in is deleted as import settles the working
folder it was left in (`abandon(_:)`): ended by a failure, or by a
crash, at the next sweep. A `ready` record is never deleted, as history
names it. `stateChangedAt`
says when it last changed state, `addedAt` when its import began.

Its faces are the song's facts (`SongFacts`), which the library's folder
no longer keeps:

- `title`, `artist` and `album`: the title as the person last named it,
  first its file's title tag or name; the artist and album from its tags.
  Import Again never changes the title, and keeps an artist or album its
  file no longer has. The title names the song's practice wherever it
  shows (the Journal page, Progress, a setlist, a shared report), in the
  library or gone from it (`SongNames`).
- `recordingSeconds`: how long the recording is, measured as it was
  imported; it tells one recording of a title from another, even once
  its tracks are deleted.
- `recordingTuningSemitones`: how far from A = 440 Hz the recording was
  found, when it was measured.
- `stemsID`: which `stems-<stemsID>` folder of the song's plays,
  changed in one write as tracks made again replace the old. How far its
  four tracks were scaled down together as they were written, which
  playback and export undo, is not here but in the tracks' own tags
  (*Files beside the store*, *Songs*): kept in the journal until schema
  26, it went with every journal set aside, and tracks already scaled
  can't give it back, so each song added again played quieter by its
  headroom, and so did its exports.
- `tempo` (`SongTempo`): two tempos, kept apart. The found
  (`foundTempoBPM`) is the one found in the recording as it was
  imported, or, for a song with no tempo at all, the tempo of the beats
  the player finds in its drums as it first opens, where that gives a
  song's beat (40–240 BPM); a song with a tempo, found or confirmed,
  never takes the beats' over it. The confirmed (`confirmedTempoBPM`)
  is the one a person confirmed in Song Tempo. The confirmed is the
  song's full speed, else the found. A correction is one write of the
  confirmed, and Undo takes it back; Import Again finds the tempo anew
  and leaves the confirmed. Every rep and goal on the song keeps a share
  of its full speed, so none changes.
- `key` (`SongKey`): the key heard in the song's sound, found as the
  player first opens it (`heardKeyHome`, `heardKeyModeValue`), and the
  one a person chose (`chosenKeyHome`, `chosenKeyModeValue`), each a
  home from 0 (C) to 11 (B) and a mode, kept apart. A key heard again
  never replaces the one chosen, nor does Import Again, which finds no
  key. Theory, Cards and setlists list the songs by it.
- `tuning` (`SongTuning`): how the band recorded the song, as a person
  said in the player's Tuning sheet: the guitar's tuning
  (`guitarTuningValue`, a `GuitarTuning`'s raw value) and the band's
  capo (`recordedCapo`, 0 for none). Standard with no capo until someone
  says otherwise; Import Again, which finds neither, leaves them. The
  player shifts the song by it, export makes copies in standard tuning,
  and a setlist says what to change between songs.
- `bar` (`SongBar`): the beats in a bar its click counts
  (`beatsPerBar`, 4 until someone says otherwise, 3 for a waltz) and
  how many clicks after the first played the accent falls
  (`accentOffset`), set in the player's click controls
  (`setBar(_:ofSong:)`). A waltz is a waltz whoever plays it, so it is
  the song's, not a person's setup. It is kept as one a click can play,
  as the player reads it: a bar of no beats is four accented on the
  first, and an accent before the first click is on it; one moved past
  a shorter bar stays as moved, for the longer bar to get it back.

Its tab is `tabID`, `tabStartSeconds` and `tabBeatsPerQuarter`
(`AdoptedTab`), all three or none (`setTab(_:ofSong:)`): which tab file
beside the song is its tab, named for the tab's ID, `tab-<tabID>.<ext>`,
where bar 1 starts in the recording, and the song's beats to each of the
tab's quarter notes. A tab imported in place of another is written under
its own name first, then named here in one write, and only then is the
old file deleted, so a write that fails leaves the old tab as it was;
Import Again, which finds no tab, leaves it.

Its sections are `SectionRecord`s, which go with it. `sectionsFoundAt`
says when sections were first found in its sound, none found included:
the player looks for them as the song opens only while it is nil, so a
person who removed every section keeps none.

Its chords are `SongChord`s, the progression, and `TimelineChord`s, its
chords in time, which go with it. Two dates say where the chords in time
came from (`ChordTimeline.Source`). `chordsFoundAt` says when Find Chords
last kept the chords found in its sound, none found included
(`keepFoundChords(_:of:at:)`): while it is set, the lane's button reads
*Find Chords Again*. `chordsCorrectedAt` says when a person last changed
the chords in time, by adding, renaming or removing one
(`correctChords(_:of:at:)`), and goes back to nil as chords found
replace theirs: while it is set, finding the chords again asks first,
and the journal is the one that decides: it refuses a draft kept over
them unasked (`Failure.chordsChanged`), as a window may have read them
before another changed them, and keeps one only through
`replaceChords(withFound:of:at:)`, once the person said it may. Found
alone, they are a draft as found; both, found and then corrected;
changed alone, added by a person and never found. A song with neither,
and no chord in time, has no chords yet. Each find returns what it
replaced, both dates with the chords (`ChordsReplaced`), which
`restoreChords(before:of:)` puts back for Edit › Undo, and its own
return for Redo, only while the song still has the chords that replaced
them (`Failure.chordsChanged` otherwise). It reads them back once saved:
chords removed leave the record's timeline only then.

Its lyrics are `LyricLine`s, which go with it. `lyricsRemovedAt` says
when a person last removed them (`removeLyrics(of:at:)`): while it is
set, the song has no lines, and the player doesn't look its lyrics up on
its own, though the person may; lyrics kept again clear it
(`keepLyrics(_:of:)`). `coverArtNotFoundAt` says when a lookup last found
no cover art for it (`noteCoverArtNotFound(of:at:)`), so it isn't asked
again for a month (`CoverArt.retryAfter`). It isn't a copy of the cover
file: one says a lookup found nothing, and a cover beside the song wins.

### `SongChord`

One chord of a song's progression, the same for everyone: the chords a
person typed in the chord changes step, in the order they come, repeats
included, each at its `position` from 0, spelled as `Chord(symbol:)`
spells it. The changes between neighbors are what the drill practices,
and the progression weighs most in the song's likely key. Kept in place
by position (`setProgression(_:of:)`). The shape each person chose to
play each chord is theirs, in their setup of the song
(`ChordShapeChoice`).

### `TimelineChord`

One chord of a song in time, the same for everyone: found in its sound
or added by a person, sounding from `timeSeconds` until the next. Time
orders them, one at each time, so no position is kept. Kept in place by
time: a chord renamed at a time keeps its row. With no progression
typed, they weigh in the song's likely key.

### `LyricLine`

One line of a song's lyrics, the same for everyone: imported from an
`.lrc` or text file, or looked up in LRCLIB, its words (empty for a gap
between verses) and when it is sung (`timeSeconds`, nil for plain
lyrics), at its `position` from 0 in the order sung. Kept in place by
position (`keepLyrics(_:of:)`), and removed all at once, which marks the
song's lyrics removed.

### `SectionRecord`

One section of a song (Verse, Chorus), the same for everyone: its
identity, which the player names it by, its name, its edges in seconds
of the song, and whether a person confirmed it or it is only suggested.
History names it one way: a step on it, a rep over it, a review's part
and the part a run slipped in, a goal or a suggested goal on it. A song's
sections are kept in place, by identity, in one write
(`setSections(_:of:leeway:at:)`): one changed keeps its identity, so a
rename or a moved edge leaves history naming it as it is now; one
removed is retired (`retiredAt`) while history or anyone's rig for it
names it, and deleted otherwise. A retired section is none of its
song's, yet history goes on naming it, and one that comes back, as with
Undo, is one of the song's again, with everyone's rig for it.

One rule says when two sections are the same part of the song, marked
apart (`SongSection.isSamePart(as:leeway:)`): each edge within the
leeway of the other's, a bar as the player gives it, and the two
overlapping by at least 80% of the shorter. So a chorus found a beat
inside one kept is that chorus, a riff inside a verse isn't the verse,
and two short sections a bar apart aren't one. Of several, the nearest
(least edge distance) is the match. It is used both ways:

- A section marked by hand, new by identity, that is the same part as
  one of the song's retired takes that one's identity, with the new
  name and edges, so history and Progress never split into two
  choruses.
- Sections found in the song's sound
  (`keepFoundSections(_:of:leeway:at:)`) keep the identity of one the
  song has, or had retired, that is the same part, with the person's
  name and edges; a retired one is the song's again. The rest are added,
  unconfirmed.

New history names
a section only of a song ready, as it names the song itself: a goal or a
suggested goal on a part of a song in the Trash is refused
(`Failure.songUnknown`), while history written before stays. It may
name a retired section, which history goes on naming.

### `PlayTime`

Time spent playing a song outside a session, or playing freely with no
song: playing, not practice, unless the person counts it. It keeps the
day it counts for, in the time zone it began in.

### `SongProgress`

Where a person is with one song (wanting to learn it, working on it, able
to play it, or fully learned), when that last changed, when it first
reached Can play, and when it last came into Can play from outside it,
which its reviews count from: a song moved back to Working On and learned
again starts over. A song in Can play always has that date. It also keeps
how those reviews went, derived (*Derived data*): when the whole song was
last reviewed in an ended session since that date, and how many of the
latest such reviews stopped before the end, in a row, which is what
Today orders a person's reviews by.

### `SongSetup`

How one person set one song up in the player, theirs alone: the speed
(`speed`), the key (`keyShiftSemitones`), whether the recording's tuning
is pulled to the tuner's A, as Settings › Advanced sets it (Match Your
Tuner, `correctsTuning`), and the song's own click, on or off at
a level kept while off (`isClickOn`, `clickLevel`), with each stem's
fader strip as a `StemStrip`, read and kept as one `SongSettings`
(`songSettings(of:for:)`, `setSongSettings(_:of:for:at:)`); and the
shape they play each chord in, a `ChordShapeChoice` each
(`chordShapes(of:for:)`, `setChordShapes(_:of:for:)`); the rig each
section plays with, a `SectionRig` each, and how their rig changes
during the song, by section or with their pedal
(`rigSwitchingValue`, nil by section), read as one `SectionRigs`
(`sectionRigs(of:for:)`, `setRig(_:of:ofSong:for:)`,
`setRigSwitching(_:of:for:)`); and the part of the song's tab they show
(`tabPart`, by its position in the file), with the tab it was chosen
from (`tabID`): a tab adopted since, another file with other parts,
shows its first (`tabPart(of:for:)`, `setTabPart(_:ofTab:of:for:)`).
`tabID` is a kept fact (*Kept facts*). Two people
practicing one song on one Mac each keep their own: the guitarist's "no
guitar, 75%" isn't the singer's. The first write of any part of it makes
the row, the one way one is made; each part is written alone, so the
player's half-second save never writes over a part chosen elsewhere. A
read makes nothing: someone who never set a song up plays it as
recorded (`SongSettings()`), and reads only their own. The speed is
kept within the slider's range (`SongSettings.speedRange`), one that is
no number as recorded, and the key within what Key offers, an octave
either way (`KeyShift.playable`).
`settingsChangedAt` says when they last kept the player's settings, nil
while they never have, when the columns hold the defaults. It goes with
the person, its strips with it.

### `StemStrip`

One stem's fader strip in a person's setup of a song: its volume, mute,
solo and placement (`stemValue`, `volume`, `isMuted`, `isSoloed`,
`placementValue`, a `StemSettings`). A stem with no strip plays at its
defaults, as recorded, centered; one the person's settings leave out is
deleted as they are kept. Its volume is a gain from silent, 0, up, and
one that is no number is kept as separated, 1. A later build of the
same version may add a stem or a placement, a raw value added: a strip
of a stem this build doesn't know is kept as it is, and a placement it
doesn't know reads as centered and stays until another is chosen.

### `ChordShapeChoice`

The way a person chose to play one of a song's chords, in their setup
of it: the chord (`chordSymbol`, in the song's recorded key, before Key
moves it, as `Chord(symbol:)` spells it: one spelling for each root and
quality, whatever the key, so E♭ and G♯m) and the shape (`voicingID`, a `Voicing`'s id). A person's
shapes for a song are kept whole, as they choose: a chord their choice
leaves out loses its shape, so a chord gone from the song loses its
shape at their next choice, and no one's shapes change by another
person's write. Until then it is read past: `chordShapes(of:for:)`
gives only the chords the song's progression has.

### `SectionRig`

The rig, A to D (`slotValue`, a `RigSlot`'s raw value), a person chose
for one of a song's sections, in their setup of it. It links to its
section one way, as history does, but it is someone's current choice,
not a record of what happened: the one `choice` link to a section in
`Journal.oneWayLinks`. A section removed from the song keeps its rigs,
everyone's, as it keeps the history that names it: it is retired, not
deleted, while a rig names it, and its rigs are read past
(`sectionRigs(of:for:)` gives none for it) until it comes back, as with
Undo, when each person's rig plays again as they chose it, and as a
chord gone from the progression keeps its shape. A rig is
only ever chosen for a section of the setup's song that isn't retired
(`Failure.sectionUnknown` otherwise). Its link to the section has no
inverse: with one, the removal's statement on a person's setups failed
on the section's side.

### `TakeRecord`

A take a person recorded of a song, by its identity (`id`), which
names its sound, a file beside the song in their takes folder: where
it starts in the song's tracks (`sourceStartStemFrame`, a frame of the
stems, at 44.1 kHz), the speed and pitch the song played at (`speed`;
its Key, `keyShiftSemitones`, and how far Match Your Tuner moved the
recording, `tuningCorrectionSemitones`), when (`recordedAt`), and
whether it plays along (`isHeard`), read as `TakeFacts`. A take is in
real time, so it plays along only with the song at the speed it was
recorded at, and within what a tuner calls in tune (3 cents) of its
pitch, so Import Again measuring the recording a cent apart leaves it
playing; the player holds out any other, and its list says the speed
and Key, and what one held out plays along at
(`Take.needs(toPlayAlongWith:)`): with Match Your Tuner on, the tuner's
A it was recorded with is the take's pull added to the recording's
measure, so no column keeps it. A take is only ever its own
person's: only they list, hear, change or delete it
(`takes(of:recordedBy:)`, `addTake(_:of:recordedBy:)`,
`setHeard(_:ofTake:recordedBy:)`, `deleteTake(_:recordedBy:)`), and
only their report offers to send it, read in one fetch over its days
(`takes(recordedBy:in:)`).
Of others' takes, only whether they keep any is said
(`othersHaveTakes(of:besides:)`), and a person's own are counted for
their removal (`takeCount(recordedBy:)`); what goes with a song's
folder is counted from its files. A take kept again, as Try Again after a
failed save writes it, is kept once, by its identity, as given last;
its identity added as another person's take, or of another song, is
refused (`Failure.takeIdentityInUse`), as its sound is one file in one
song's folder, in one person's takes. It links to its
person and its song one way, and goes first as its person is removed;
`removedPeople()` says who was removed, and when (`RemovedPerson`), for
their takes' files to be swept from the songs' folders.

### `Setlist`

A person's ordered list of songs to play through, one after another.

### `SetlistEntry`

One song at one place in a setlist; a song may come more than once.
Removing the setlist removes its entries. A song added must be in the
library; one the setlist holds stays through the Trash, as Put Back may
bring it back, so the setlist can still be changed around it.

### `Goal`

Something to reach on the days it is for: a tempo, a clean streak,
minutes, or anything the person writes; set by the person, their teacher
or PracticeKit. A goal with a number names the one item whose reps count
toward it: a song (one way, to its record), a section (one way, to its
record: its song is the section's), or a scale or chord change (by its id
in the catalogs). Its day is a calendar day, and a teacher's goal runs
every day from it to the day it is due by, both included: "by Dec 18"
means every day until then.

- **Faces:** `aim` (`Goal.Aim`): words, a tempo or a clean streak on its
  item, or minutes. A tempo (`TempoTarget`) on a song or a part is a
  share of the song's full speed (`targetSpeed`), read as a BPM at its
  tempo now, and met by a run shown at that BPM or faster; on a scale or
  a chord change it is the metronome's BPM (`targetBPM`).
  `said(cleanInARow:naming:tempo:)` reads it, every measured aim one
  way.
- **Kept facts:** only a goal in words keeps words. The app says a
  measured goal from its aim, with its item's name, so what it says never
  disagrees with the number that checks it off, and a song renamed or a
  tempo corrected reads anew.

### `HelpShown`

A time the coach offered help in a session, and why ("Three misses in a
row", "Stuck"), by the reason's id. With the suggestions taken, it shows
which troubles come up and what was tried for each.

### `HelpTaken`

A suggestion from the coach the person took in a session, by its id in
the coach's catalog, with the amount for "Slow down 10 BPM." as a share
of the song's full speed (`slowDownShare`), read as a BPM at its tempo
now, and as the share while the song has none ("Slow down 10%."): one
fact, the share, whatever the tempo. Its words are the
catalog's as it is read, so rewording a suggestion never changes what
was taken.

### `LessonDay`

A day the person had a lesson, how it went, and their note on it. Its day
is the calendar day it was marked on, in the time zone then.

### `ScaleProgress`

How far a person has got with one scale on the scale path: when they passed
it all, with its passes and runs from memory as its own children. The parts
passed and when it was last reviewed are read from those children, never
kept twice.

### `GatePartPass`

When a person passed one part of a scale's gate: first, and again after a
slip from memory put it back. Read only through its progress.

### `ScaleColdRun`

One run of a passed scale from memory, clean or missed: a check in the days
after it passed, or the first run of its weekly review; a miss that slipped
names the part it put back. Not a session's rep, which counts toward the
scale its step works on. Read only through its progress, which a run needs:
a run of a scale never started is refused.

### `ChangeDrill`

One minute of changes between two chords, in a song or with none: how many
clean changes the person made.

### `CardReview`

A person's place with one flash card: its Leitner box, which the
schedule's rule set at the last answer (replaying a later rule over the
answers could disagree), and its answers. When it was last answered is its
latest answer's time, never a copy.

### `CardAnswer`

Each answer to a flash card, right or wrong: the schedule reads a card's
latest answer as far back as a review can keep it from being due (a week),
and Progress whether cards come right the first time more often.

### `QuizDay`

A day's Daily Quiz: written at Start, which uses up the calendar day it
was started on, and ended when the last question is answered or the
person leaves it (a quiz still under way from an earlier day ends early,
as it started). Its answers are its own. It also keeps, derived, how many
of its answers are of a topic and a rank the quiz names, and how many of
those were right, its score: the quiz's streak, its perfect 10s and its
days ever read them without reading a day's answers. Its standings at the day's end are `QuizDayStanding`
rows.

### `QuizAnswer`

One question of a day's quiz: which, its topic and rank as the bank had
them when asked (the bank is tuned between versions), and how it went.

### `QuizDayStanding`

One topic's standing at the end of one quiz day: its rating, how many of
its questions were answered and missed so far, and the best rank
reached. Derived; key: quiz day, topic. It goes with its quiz day.

### `QuizQuestionSummary`

A person's latest answer to one quiz question over their ended quiz
days: its day, its place in that day's quiz and how it went, so the
quiz's planner reads a row a question instead of every answer. Derived;
key: person, question.

### `TheoryLessonDone`

A Theory page lesson the person marked done.

### `ReportComment`

A reviewer's comment from a report reply: on a session, a day, or the
report's days as a whole, kept on the comment itself. It keeps the
reviewer's identity for it (`replyItemID`, which every send of it carries)
and when the reply it last came in was sent, so a reply sent before, opened
again, changes nothing.

### `ReportSuggestion`

Something a reviewer suggested, waiting for the person to accept or decline
it: a goal, its aim kept as a goal keeps it (`aim`) and the day it is due
by; or a song's new status. Like a comment, it keeps the reviewer's
identity for it and when it was last sent.

### `TakenBackReplyItem`

A comment or suggestion a later reply took out, and when that reply was
sent: an earlier reply, opened again, doesn't bring it back. One reply item
of one person is held (a comment or a suggestion), taken back (this), or
absent, never two at once (`ReplyItemState`).

## Faces: columns that mean one thing together

Each face below spans columns, or models kept side by side, whose values
are allowed only in the combinations listed.

- **A person's online lookups** (`Person`): not asked, with no time
  chosen (both lookups off); or chosen at a time, each on or off.
- **A goal** (`Goal`): a `text` goal has words, and neither a target nor
  an item; a `tempo`, `streak` or `time` goal has a target (the tempo, the
  clean reps in a row, the minutes) and no words, a `tempo` or `streak`
  goal the item whose reps count, and a `time` goal none. A tempo on a
  song or a part is a share of full speed, and on a scale or a chord
  change a metronome's BPM, never both. Its last day is
  its own day, or for a teacher's goal a later one it is due by.
- **A goal's item** (`Goal`): its kind and exactly the column that kind
  names: a song's record, a section's record (no song: the section's is
  its song), or a scale's or chord change's id.
- **What a step worked on** (`SessionStep`): a part of the song only on a
  step that plays the song (hearing it, playing it, eyes closed); a
  catalog id only on a scale, chord changes or warm-up step; a song only
  on a review.
- **A rep's tempo** (`RepRecord`): a song's speed in a step that plays a
  song (hearing it, playing it, reviewing it, eyes closed), a
  metronome's BPM in any other, or neither; never both.
- **What a rep covered** (`RepRecord`): the whole song, with no section
  and no loop; a section, with its record; a plain
  loop, with no section; or the click alone, with no section. Any but the
  whole song may keep the loop it was played over, its start, end and
  leeway together. A rep of a step that doesn't play its session's song
  says nothing for the whole song.
- **A run through** (`RunThroughRecord`): a review step's first rep; a
  review or a play-through, of the whole song or one part (its section,
  or none); a run that wasn't clean says how it
  went (kept going or stopped) once the person says, and may name the
  part it slipped in. A clean run says neither.
- **A scale's progress** (`ScaleProgress`, `GatePartPass`,
  `ScaleColdRun`): a part is passed while its latest pass comes after the
  latest slip that put it back; the scale was last reviewed at its latest
  run since it passed, and never while it is not passed.
- **A quiz's state** (`QuizDay`): under way, with no end; or ended at a
  time, early or not.
- **A comment's subject** (`ReportComment`): a session (its identity),
  a day, or the report's days as a whole (a period's start and end):
  exactly one.
- **A suggestion** (`ReportSuggestion`): a goal, with its kind and day
  due by, and its words, target and item as a goal's; or a status, with
  its song and the status, and none of a goal's columns. It is pending,
  accepted or declined.
- **A reply item** (`ReportComment`, `ReportSuggestion`,
  `TakenBackReplyItem`): for one person and one `replyItemID`, at most
  one row across the three.
- **A song's place** (`SongProgress`): a song in Can play has the date
  it came into it (`cameIntoCanPlayAt`), which its reviews count from; one
  out of Can play keeps the date it last came, or none if it never has.
  Its reviews' stopped count is only with a last review, and that only
  with the date, at or after it.
- **A song's chords in time** (`SongRecord`): where they came from, by
  `chordsFoundAt` and `chordsCorrectedAt`: found; found and then
  corrected; or added by a person, never found. With neither date it has
  no chords in time.

## Kept facts: copies that are not copies

Each column below repeats something found elsewhere, and is kept because it
records what was true then, which the original no longer says once it
changes.

| Column | Why it is a fact |
| --- | --- |
| `RepRecord.loopStartSeconds`, `loopEndSeconds` | where the loop was then; a section's edges can move later |
| `ReportComment.author`, `ReportSuggestion.author` | the reviewer as their reply named them |
| `CardReview.box` | the schedule's decision at the last answer, by its rule then |
| `ScaleProgress.passedAt` | the gate's decision when it passed; which parts a gate asks for is code |
| `QuizAnswer.topic`, `rank` | what the quiz asked then; the bank's ranks are tuned between versions |
| `dayValue` on `Goal`, `QuizDay`, `LessonDay` | the calendar day it counted for, in the time zone then; no time kept beside it gives that day back after a move between time zones. It is a `DayNumber`, a count of days from 2001-01-01, taken from the day's date at midnight in a fixed GMT calendar, so daylight saving never shortens or lengthens a day |
| `SongSetup.tabID` | which tab the person's part was chosen from; the song's `tabID` moves on when a new tab is adopted, and a part of the old one means nothing in the new |
| `PracticeSession.dayValue`, `PlayTime.dayValue` | the day it counts for, in the time zone it began in. Grouping by today's time zone would move old practice after travel. |
| `TakeRecord.speed`, `keyShiftSemitones` | how the song played as the take was recorded, the same names as the person's `SongSetup`; their setup moves on, and the take plays along only at these |
| `TakeRecord.tuningCorrectionSemitones` | how far Match Your Tuner moved the song under the take. It is worked out from the song's measured tuning (measured anew by Import Again), the person's Match Your Tuner and their pitch of A (`PersonPreferences.pitchOfAHertz`); each can change later, and the recording doesn't |

## Derived data: copies kept current

Some answers would otherwise read a person's whole history: the tempo a
song was held at each day, the day it was first held at full speed, its
cold runs, its reviews since it came into Can play, a quiz topic's
rating and misses, and a quiz question's latest answer. The journal
keeps those answers in rows, or columns, of their own.

- **They describe ended sessions and ended quizzes.** An open one is
  read from its own rows.
- **Each field has one fold,** a function of the rows it comes from
  (`DaySummaryFold`, `ReviewFold`, `QuizStandingsFold`), and nothing
  else writes it.
- **Every write that touches an ended session or quiz recomputes what
  it touched, in the same save.** That is ending one, saving a loop as
  a section (a span of days a save, newest first, each marking that
  span's runs and recomputing its days; Quit and choosing another
  library wait for one under way, so only a crash leaves it part-way,
  the days it hadn't reached keeping their runs as the loop's, each
  day's summaries still its runs'), a rep, a step's item, a run
  through or an answer written after the end, as Try Again writes one,
  and a song coming into Can play. No observer or hook does it. A Debug
  build fails a write that changed a day's sessions, a song's reviews
  or a quiz day's answers, and left what is derived of them as it was
  (`Journal.Failure.derivedFactsNotKept`).
- **A quiz day's standings are the day before's, with its answers
  taken in the order asked,** so an answer kept after its day ended
  moves every ended day after it, and they are all folded again, with
  the latest answer to each question those days hold: the last in the
  order asked. Two answers at one place, which the app never keeps and
  the order rule flags, are taken in the order of their stored values,
  as a fetch returns them in no fixed order.
- **A song's reviews are counted on as each session ends,** from what
  its progress keeps, its runs the newest; where they may not be (a
  later session ended already), or as a run through is rated again, a
  review moves to another song or the song comes into Can play, they
  are counted from scratch: the person's ended sessions newest first by
  their start, back to the first whole review since that didn't stop.
  A person's sessions never overlap, so that walk reads them in the
  order they were played, across a date line too.
- **A changed fold, rule or derived row rebuilds.** A person whose
  rows were built with another fingerprint
  (`Journal.derivedFactsFingerprint`, over the rules, the derived rows'
  layout, a revision raised by hand for a change to how they are
  written, and each fold's output on a golden history written in the
  source) has every derived row written afresh from their sessions and
  quiz days when chosen, a slice at a time, and their derived answers
  wait until then.
- **Tests hold every save to it.** The journal's tests check the rules
  below that walk a history after each save, and write seeded random
  histories through every write in the table, comparing the rows with
  what the history's readers say.

| Rows | Derived from | Recomputed by | Read by |
| --- | --- | --- | --- |
| `SongDaySummary`, `SectionDaySummary` | the person's ended sessions that day | ending a session; saving a loop as a section; a rep, step, or run through written after the end | a session's start (where each song was left off, its held tempos, its first day at full speed and tries alone, its latest run through); a step's tempo ladder as it passes (the earlier days it held); Today (each recent song's momentum and where it was left off); Progress's tempo lines; a report's starting tempos |
| `SongProgress.lastWholeReviewAt`, `wholeReviewsStoppedInARow` | whole reviews since `cameIntoCanPlayAt`, in ended sessions | ending a session; rating a run through after the end; a review moved to another song after the end; coming into Can play | Today's reviews, in the order it offers them; a session's start (a review song's stopped reviews, to offer Move to Working On) |
| `QuizDayStanding` | the previous ended quiz day's standings and the day's answers | ending a quiz; an answer kept after the end | the quiz's open and results (each topic's standing); the quiz's planner (the newest ended day's misses); Progress's quiz ratings over the range and its standings now |
| `QuizDay.namedAnswerCount`, `rightAnswerCount` | the day's answers alone | ending a quiz; an answer kept after the end | the quiz's open and results (its streak, perfect 10s and days ever); Progress's quiz days |
| `QuizQuestionSummary` | the question's answers in the person's ended quiz days | ending a quiz; an answer kept after the end | the quiz's planner |

Speeds are shares of full speed, so a tempo correction changes no
derived row: each reads its BPM anew, as runs do. The quiz's readers
and Today's reviews add a quiz day or session still under way from its
own rows, as today's quiz answers are for its results; the tempo
readers (a session's start and its ladder, Today's momentum and where
a song was left off, Progress's tempo lines, a report's starting
tempos) read ended sessions only.

## Rules a journal keeps

`Journal.invariantViolations()`, of the `JournalInvariants` SPI, checks
each rule below with fetches alone, in a context of its own, and returns
each rule rows break, with how many. Tests run it. Every Debug launch
runs `openingInvariantViolations()`, the same less the rules that walk a
history row by row in memory (the orders and positions, a section's
song, a chord's spelling, a session's day, a day summary folded
afresh), which take seconds on a decade of practice.
Each rule has a line here by the name the check gives it
(`InvariantTests` checks).

**Natural keys.** No two rows share one. A find-or-create is the only
insert, and no model declares `#Unique`. The shape listing notes each.

- `key Person (id)`, `key RemovedPerson (id)`, `key SongRecord (id)` and
  `key SectionRecord (id)`: one row for each identity.
- `key TimelineChord (song, timeSeconds)`: one chord in time at each
  time of a song.
- `key SongProgress (person, song)`: one status for a person's song.
- `key SongSetup (person, song)`: one setup for a person's song,
  `key StemStrip (setup, stemValue)`: one strip for each of its stems,
  `key ChordShapeChoice (setup, chordSymbol)`: one shape for each of
  its chords, and `key SectionRig (setup, section)`: one rig for each
  of its sections.
- `key SavedRig (person, slotValue)`: one rig in each of a person's
  slots.
- `key PedalAssignment (person, actionValue)` and
  `key PedalAssignment (person, trigger)`: one press for each of a
  person's actions, and one action for each press, a MIDI message by
  its kind, channel and number, a key by its code.
- `key PersonPreferences (person)`: one row of preferences a person.
- `key SoundDeviceRecord (uid)`: one row a device.
- `key TakeRecord (id)`: one row for each take, which names its sound.
- `key CardReview (person, cardID)`: one standing for a person's card.
- `key ScaleProgress (person, scaleID)`: one progress for a person's
  scale.
- `key QuizDay (person, dayValue)` and `key LessonDay (person, dayValue)`:
  one of each for a person's day.
- `key TheoryLessonDone (person, lessonID)`: one mark for a person's
  lesson.
- `key RunThroughRecord (rep)`: one rating for a run.
- `key SongDaySummary (person, song, dayValue)` and
  `key SectionDaySummary (person, song, sectionID, dayValue)`: one
  summary for a person's day of a song, and of a section.
- `key QuizDayStanding (quizDay, topicValue)`: one standing for a
  topic at the end of a quiz day.
- `key QuizQuestionSummary (person, questionID)`: one latest answer
  for a person's question.
- `key reply item (person, replyItemID)`: a reply's item is a person's
  comment, suggestion or item taken back, one row of the three.

**Positions.** The rows of one parent hold the positions from 0 to one
fewer than their count.

- `order SessionStep.order`, a step's natural key with its session.
- `order SetlistEntry.position`. An entry always has its setlist, as
  every child's link to the parent holding it is required (a test reads
  the listing for it): one let go would group with the others under no
  setlist, where no rule finds it.
- `order QuizAnswer.order`.
- `order SongChord.position`, a chord's natural key with its song.
- `order LyricLine.position`, a line's natural key with its song.

**One-way links.** Each names a parent that is there: one rule for each
entry of `Journal.oneWayLinks`, which `InvariantTests` checks against the
listing's one-way lines. A row left for a person removed is caught here
once the person is gone.

- To a person: `link TakeRecord.person`, `link PracticeSession.person`,
  `link Goal.person`,
  `link PlayTime.person`, `link QuizDay.person`,
  `link QuizQuestionSummary.person`, `link ChangeDrill.person`,
  `link LessonDay.person`, `link CardReview.person`,
  `link ScaleProgress.person`, `link Setlist.person`,
  `link SongProgress.person`, `link SongSetup.person`,
  `link PersonPreferences.person`, `link SavedRig.person`,
  `link PedalAssignment.person`,
  `link TheoryLessonDone.person`,
  `link ReportComment.person`, `link ReportSuggestion.person`,
  `link TakenBackReplyItem.person`, `link SongDaySummary.person` and
  `link SectionDaySummary.person`.
- To a song: `link ChangeDrill.song`, `link Goal.itemSong`,
  `link PlayTime.song`, `link PracticeSession.song`,
  `link ReportSuggestion.itemSong`, `link SessionStep.reviewedSong`,
  `link SetlistEntry.song`, `link SongProgress.song`,
  `link SongSetup.song`, `link TakeRecord.song`,
  `link SongDaySummary.song` and
  `link SectionDaySummary.song`.
- To a section: `link Goal.itemSection`, `link RepRecord.coveredSection`,
  `link ReportSuggestion.itemSection`, `link RunThroughRecord.part`,
  `link RunThroughRecord.slippedPart` and `link SessionStep.itemSection`.
  They are history, so a section one names is retired, never deleted;
  so is one `link SectionRig.section` names, a choice kept for the
  section to come back to.
- To a sound device: `link PersonPreferences.inputDevice` and
  `link PersonPreferences.outputDevice`, choices, which `nullify`: a
  device one names is never deleted (`chosen SoundDeviceRecord`,
  below).

**Faces.** The columns that mean one thing together hold one of the
combinations their face reads.

- `face PracticeSession.ending`: `endedAt` and `endingValue` are set
  together.
- `face SessionStep.item`: the reviewed song only on a review step, a
  part only on a step that plays or hears the song, and a catalog item
  only on a scale, chord changes or warm-up step (the warm-up's
  exercise).
- `face SessionStep.actualSeconds`: set only once its session ended.
- `face RepRecord.coverage`: the section is linked exactly when it
  covered a section.
- `face RepRecord.loop`: the loop's start, end and leeway are set
  together.
- `face RunThroughRecord.rep`: a run through is a review step's rep's.
- `face RepRecord.tempo`: a song's speed and a metronome's BPM never
  both; the speed only in a step that plays a song, the BPM only in one
  that plays none.
- `face HelpTaken.slowDownShare`: set only when the suggestion was "slow
  down by".
- `face QuizDay.ending`: ended early only once it ended.
- `face SongRecord.key`: each key, heard or chosen, is a home from 0 to
  11 with a mode, or neither.
- `face SongRecord.tuning`: a tuning this build names, and the band's
  capo none or a fret up to the 12th.
- `face SongChord.chord`, `face TimelineChord.chord` and
  `face ChordShapeChoice.chord`: a chord spelled as `Chord(symbol:)`
  spells it now, so one chord is one symbol.
- `face SongRecord.lyrics`: lyrics marked removed have no lines.
- `face SongRecord.chords`: a song with chords in time says where they
  came from, by one of its two dates.
- `face SongSetup.tab`: a person's tab part with the tab it was chosen
  from, both or neither, a part from 0.
- `face SongRecord.bar`: a bar of a beat at least, its accent on the
  first click played or after.
- `face SongSetup.speed`: a speed the slider offers
  (`SongSettings.speedRange`), and `face SongSetup.key`: a key Key
  offers, an octave either way at most (`KeyShift.playable`).
- `face StemStrip.volume`: a fader's gain, from silent, 0, up.
- `face PersonPreferences.guitarInput`: one input has its index, 0 or
  more, and the pair none.
- `face Person.secondSitting`: a second sitting waiting has its day and
  its day's minutes, more than none; none waiting has neither.
- `face PedalAssignment.trigger`: a MIDI message's channel, 1 to 16, and
  number, 0 to 127, and no key; a key's code and no channel or number.
- `face TakeRecord.place`: a take starts at or after the song's first
  frame, and was recorded at a speed.
- `face TakeRecord.key`: a take was recorded in a Key the player
  plays, an octave either way at most (`KeyShift.playable`).
- `face TakeRecord.tuning`: a take's pull toward the tuner is none, or
  one Match Your Tuner makes: past what a tuner hears (`InTune.cents`,
  as one within it isn't made) and under a semitone (the tuner's A
  moves at most 40 cents, and a recording is measured within 50 of
  A = 440 Hz). Cents written as semitones break it.
- `face SongRecord.tab`: the tab's ID, where bar 1 starts and the beats to
  each quarter note, all three or none; bar 1 at or after the
  recording's start, and some beats to a quarter.
- `face SongRecord.state`: a song in the Trash says where its folder went
  there (`trashedPath`), and a song importing or ready doesn't.
- `face SongProgress.cameIntoCanPlayAt`: Can play has its date: a song in
  Can play has `cameIntoCanPlayAt`, which its reviews count from.
- `face SongProgress.reviews`: a stopped count, never below zero, only
  with a last whole review, and that only with `cameIntoCanPlayAt`, at
  or after it.
- `face Goal.aim`: a goal in words with its words, no target and no item;
  a tempo, streak or time goal with its one target and no words; a tempo
  a share of full speed on a song or part, and a metronome's BPM on a
  scale or chord change; a tempo or streak on an item, and minutes on
  none.
- `face Goal.days`: its last day not before its day.
- `face Goal.item`: one item or none: each item column set only for its
  kind, and each kind with its column set.
- `face ReportSuggestion.proposal`: its item as a goal's; a suggested goal
  with its kind and due day and no status, and its words, target and item
  as `face Goal.aim` keeps a goal's, a tempo as a share of full speed
  alone; a suggested status with its status
  and song, and nothing of a goal's.
- `face ReportComment.subject`: about one session, one day or one period
  (both its ends), or none of them, which is the report's days.
- `face SongDaySummary.practiced`: a last speed implies practiced. A
  summary with a last speed played, or any other speed, a pass or a
  cold run, is a day the song was practiced; and a day neither practiced
  nor run through has no summary.
- `face SongDaySummary.coldRun`: a cold run's clean, guitar-off and
  key-shifted only with its speed.
- `face SectionDaySummary.speeds`: a section's day has a speed held,
  a fastest or a best.
- `face QuizDayStanding.standing`: a topic and a best rank the quiz
  names, after no fewer than no answers and no misses.
- `face QuizQuestionSummary.outcome`: a latest answer went as the quiz
  names an outcome.

**States.** A row in a state is named only as that state allows.

- `state SongRecord importing`: no row names a song still importing, so
  its import can be abandoned without touching history.

**Songs.** A part a row names is a section of the song it is about: a
session's row, the song it plays; a rig, its setup's song.

- `song SessionStep.itemSection`: a step's part is of its session's song.
- `song RepRecord.coveredSection`: a rep's section is of the song its step
  plays (a review's, the song reviewed), while it plays one. A review
  moved to another song once its runs were played is left on no song
  (`change(stepAt:of:to:)`), and its runs keep the part they were played
  over.
- `song RunThroughRecord.part` and `song RunThroughRecord.slippedPart`:
  a run through's parts are of the song its step reviews, while it
  reviews one.
- `song SectionDaySummary.sectionID`: a section's summary names a
  section of its song, retired or not, and leaves out a person being
  removed.
- `song SectionRig.section`: a rig is chosen for a section of its
  setup's song, retired or not: a retired section keeps its rigs, read
  past until it comes back.

**Days.** A session's day is where it began: the day it keeps lies
within the days its start falls on somewhere, from UTC−12 to UTC+14.
Each walks rows, and leaves out a person being removed.

- `day PracticeSession.dayValue`: a session's day.
- `day PlayTime.dayValue`: a play's day, by the same rule.

**Derived data.** Summaries match their sessions: each is its person's
ended sessions that day, folded, and each day the fold gives has its
summary. A song's reviews match its runs through, and a quiz day's
standings its person's answers. Each walks rows, and leaves out a
person being removed.

- `derived SongDaySummary`: a song's days.
- `derived SectionDaySummary`: a section's days.
- `derived SongProgress`: a song's reviews, what its person's runs
  through of it in every ended session fold to from scratch.
- `derived QuizDayStanding`: each ended quiz day's standings, what its
  person's answers fold to from their first day, one row a topic; a
  day under way keeps none.
- `derived QuizDay`: each ended quiz day's answer counts: its answers of
  a topic and a rank the quiz names, and those of them right; a day
  under way's are none.
- `derived QuizQuestionSummary`: a question's latest answer, the last of
  its person's answers to it in the ended quiz days, one row a question
  answered so.

**Rigs.** A person's rigs are none, or one in each of A to D.

- `rigs SavedRig A to D`: a person with a rig kept has one in each slot,
  A to D written out, so a slot added changes the rule too.

**Sound devices.** A device kept is one someone chose.

- `chosen SoundDeviceRecord`: a choice names each device kept, counted
  through every one-way link to a device.

**People.** A row about another row of the journal is its person's.

- `person ReportComment.aboutSessionID`: a comment about a session in
  this journal is about one of its person's. A session a reply names may
  be in another Mac's journal alone, and that breaks nothing.

## Files beside the store

- **The store** is `journal.store` in the journal's own folder,
  `~/Library/Application Support/<bundle identifier>/Journal/`, apart from
  the library: Release and Debug have different bundle identifiers, so
  their journals are apart. SQLite's `-wal` and `-shm` sit beside it.
  Nothing else in the journal's shape lives outside it. A UI test's launch
  keeps its folder in its library's temporary folder; previews and unit
  tests keep the journal in memory (`Journal.Storage`).
- **`journal.version`**, beside the store, is three lines: `version`
  followed by `Journal.schemaVersion`, `shape` followed by the fingerprint of the shape listing's layout lines,
  and `values` followed by `Journal.knownValuesFingerprint`, the
  SHA-256 of the raw values the build that kept the journal last has for
  each column the open counts (below); a file without it, as builds
  before it wrote, names none.
  It is written whole or not at all, after the first open that finds none,
  or one of this version that names another shape or another build's
  values, before that open returns, so before any row the build writes. An open reads it before
  the store: one above this build's version is refused as newer, before
  any other file of it is checked; before 1.0, one of a lower version is
  set aside (below) and a new journal made; one that can't be read is a journal that
  couldn't open, and nothing is set aside, as it says nothing of the
  store's shape. Of this version, the fingerprint doesn't decide, as
  SwiftData may describe the same schema afresh on another Mac: the
  read-only open does, and only a store it refuses is set aside.
- **How it opens** (`Journal(storage:beforeSaving:)`, `JournalOpeningTests`):
  FileManager checks first, reading nothing of the store (something in
  the way, no permission, under 100 MB free); then the version file; then
  the store's files (a log with no store); then a read-only open, which
  before 1.0 refuses a store of another shape rather than migrate it, and
  leaves it as it was, and in it one count for each stored enum's column
  of the rows holding a raw value this build has no case for, which
  refuses the journal as newer (`NewerValueTests`): only a newer build
  writes one, as a raw value added raises no version. The counts run
  only when the version file names another build's values, or none: a
  build writes only values it has, and names its own before it writes
  any, and `journal.lock` keeps every other copy out while it runs, so
  under its own the rows hold no others. A usual launch counts nothing;
  the first after an update, or after another build, counts once
  (`KnownValuesFingerprintTests`; half a second cold on the timed
  decade, `just journal-timings`). The quiz's topics
  and ranks (`QuizAnswer.rank`, `QuizDayStanding`'s `best` and
  `topicValue`) aren't counted: the quiz bank tunes them between
  versions, its folds read one they don't name, and the rebuild writes a
  standing's best rank afresh. Then the open that saves. Each refusal is a
  `Journal.OpenFailure` and leaves the folder as it found it, but an empty
  store alone, which a create that failed on a full disk leaves, and which
  is made again.
- **A journal set aside** is renamed beside `Journal/`, never deleted
  (`SettingAsideTests`): by Start Over, to `Journal (set aside
  <yyyy-MM-dd HH.mm.ss>)/`, and, before 1.0, as an open finds a journal
  of an earlier version, or of this version and another shape SwiftData
  can't read as it is, to `Journal (earlier version, set aside <when>)/`,
  without asking. A name already taken takes a number after its time, 2, then 3.
  It takes two renames: first to `… (setting aside <when>)/`, and only
  once a new journal has opened in its place, with its version file, to
  `… (set aside <when>)/`; if the new one fails, what it began goes and
  the old one is put back. The name is the marker: an open that finds a
  setting aside finishes it, named set aside if `Journal/` has its
  version file, else put back, but only into a `Journal/` holding nothing
  but what an open began; anything else there leaves both as they are,
  and the journal couldn't open. A journal folder that has its version
  file is never deleted.
- **SwiftData's change history** is trimmed to its last week as the
  journal opens (`HistoryTrimTests`): nothing reads it, and kept whole it
  would outgrow the journal.
- **Takes**: each take's sound is a file in its song's folder, under
  `takes/<person's ID>/`, named for its `TakeRecord`'s `id`
  (ARCHITECTURE.md, *The library on disk*): written before its row, and
  deleted before it, so no row names a sound the app took away
  (AudioEngine's `CLAUDE.md`, *Takes on disk*). A row whose sound went
  outside the app is listed as missing, to delete. They go with their
  person.
- **Songs** are folders of the library, `Songs/<SongID>/`, named in the
  journal by their `SongRecord`, whose `id` is the folder's name: renaming
  a song changes neither. The folder holds the song's tracks and what is
  kept beside it; its title, tags, length, tuning, tempo and which
  tracks play are in its record, its sections are `SectionRecord`s, its
  chords `SongChord`s and `TimelineChord`s, and its lyrics `LyricLine`s.
  Its tab file, `tab-<tabID>.<ext>`, is named by the record's `tabID`, so
  no column names the file; its format is the file's extension. Nothing
  of a person's is kept in it but their takes' sounds: how each plays
  the song (mix, speed, Key, chord shapes, section rigs, the part of
  the tab shown) is their `SongSetup`. Each track keeps the gain it was
  stored at in its own FLAC tags, a comment
  `PRACTICEKIT_STORED_GAIN=-1.234 dB` set as the track is written
  (`StemFiles.tag(_:storedAt:)`), which a scan reads:
  it goes wherever the tracks go, so a song added again after its
  journal was set aside plays as loud as before. Tracks written before
  schema 26 have no such tag and play a little quieter, said where Add
  Again finds them, until their song's file is imported again.

## A second context

The journal writes through one `ModelContext`, and any other context needs
a conflict plan written here before it lands: a context saving after
another silently overwrites the properties both changed. None exists yet.
The one planned is a throwaway read context for reads too long for one
turn, and its plan is that it never saves: a context that never saves
can't overwrite anything.
