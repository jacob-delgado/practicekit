# Pipeline (`Sources/Pipeline/`)

Import (separate a song into the library) and export (render practice
mixes, in `Export/`). Everything here writes into the user's library, so
the rules are about never leaving it half-written.

- **Assemble out of sight, move in last.** Work happens in a hidden folder
  under the library (`.importing/<Mac>/<launch>/<import>`), which names
  its song by its `SongID` (the `song` file) and assembles it as
  `<SongID>/stems-<uuid>/`; the scanner reads only `Songs/`. A new song
  appears only when its folder, whole, is moved to `Songs/<SongID>/` in
  one rename, between the journal's `begin` (its record, importing) and
  `finish` (ready, so listed). Tracks made again replace a song's own
  only once whole and named: the new `stems-<uuid>` folder is moved in
  beside the old, which play on, as the journal names them; then the
  journal names the new (`updateFound`, with what was measured; their
  gain is in their own tags, written with them by `StemWriter`), and
  only then are the old deleted (`ImportStaging`). A failure before
  takes the new back out; a crash before leaves them in
  the song's folder unplayed, as the journal names the old. The song
  keeps its old tracks or its new, never neither. Each window imports
  apart, so two windows saving one song take turns, app-wide, in
  process (`SongSaves`): two replacing its tracks
  (`Turn.tracks(of:)`), as one beside the other would delete, as the
  old, the tracks the other moved in while the journal names them; two
  importing one new song (`Turn.newSong(titled:in:)`, by the file's own
  title, never as numbered beside another song, which the library may
  change between the two starts, in its library), as each would find
  no song of the file and make one, where the second now finds the
  first's. The turn
  holds a replacement's working folder too, from its tracks written to
  the folder cleared: the folder may note the song's mixes it put
  aside, which the next replacement puts aside again. An import says
  it is saving only once its turn comes, so the row's Stop reaches it
  while it waits, and, stopped then, it leaves the line at once, as
  nothing of the song has changed yet (`WaitingTurnTests`). These
  turns aren't the separation's (`Turns`, below): that one passes as
  `separate` returns, before the save, so saves take turns of their
  own. An import's working folder is settled as it ends, however it ended, and a crash's by the
  next sweep: a new song whose folder is still in it, begun but never
  moved in, is forgotten first (`ImportedSongs.abandon`, which leaves a
  ready song as it is), and if the journal can't, the folder stays for a
  later sweep. A window opening its library sweeps what imports left
  (`SongImporter.sweepEarlierLaunches(at:)`), and the banner says what it
  did, once (`ImportSweep`); so does a window as a disk mounts or a Try
  Again works (the app's `SweepsWhatImportsLeft`; the mount's, UI test
  `ImportUITests.testTracksLeftAsideAreSweptAsADiskMounts`), so what this run's own
  imports couldn't settle as the library's disk went away comes back
  without waiting for another window to open. It never touches an import going now: this run's are
  known in use, and another run's on this Mac, as a build beside the
  installed app, by the `flock` each run holds on `launch.lock` in its
  folder while it runs (`ImportLaunch`); a run's folder is settled only
  once its lock can be taken, or, where it can't be (no lock file, or a
  disk that can't lock), after a week. It leaves another Mac's (or this
  Mac's under its name before Migration Assistant) and another build's
  (a release's `.importing/<UUID>/stems`, an earlier one's
  `.importing/<launch>/<import>`) for a week, as one may be importing
  still, even through days asleep. Then it puts each working folder,
  known by what it holds at whatever depth, in the Trash whole:
  **nothing another Mac or build left is deleted**. A folder is judged by one listing, and left
  alone when that fails, even for a moment. A folder of working folders
  is removed only once empty but for a lock no run holds (`rmdir`, never
  recursively), and anything else left there goes to the Trash.
  *Known limit, for developers:* a build that lays out `.importing`
  differently, run on the same Mac and library after this one (a
  downgrade, a bisect), may delete this one's working folders as its
  own, and this one a later build's, unless that build is running and
  holds its run's lock. Give such a build a library of its own.
  **Tracks an earlier build set aside are never deleted**: they go to
  the Trash, as "Earlier tracks of Harbor Road", by the song's title
  in the journal ("Earlier tracks of a song" where it can't say),
  numbered beside another of the name ("… 2"), as the Finder numbers a
  copy, so the banner never
  names what the Trash called them (`EarlierTracksTrashTests`). A
  song's mixes, made from its
  old tracks, are put aside before the journal names the new, then go to
  the Trash, named by the song's title; a disk without one keeps them
  aside in the song's folder (`SongFolder.earlierMixes(in:)`), where
  Export never counts them as made. The working folder notes where they
  went (`MixesAside`) until the replacement ends, so after a crash the
  next sweep puts them back as the song's while the journal names the
  old tracks, and sends them on to the Trash once it names the new.
- **Resumable means repeatable.** A song with all four stems is already
  imported (`SongImporter.songInLibrary(from:)`); running again skips it. A song with
  missing stems is redone whole.
- **A title is not a song.** A song is titled by its file's title tag,
  else the file's name, and the person can rename it; its folder is
  named for its `SongID`, never its title. A file is a song of the library
  only when that song has its title (or the title numbered, "Name 2")
  and is as long, within half a second, measured by its tracks, or, once
  they are deleted or damaged, by the length its journal record keeps
  (`recordingSeconds`). A
  file that can't be measured is no song's. A new song is decided as an
  import begins; as it ends, a song of the file another import has saved
  meanwhile is imported into instead. Another song of the title goes
  beside it as "Name 2", never over it.
- **Cancellation stops before writing.** Long work checks
  `Task.checkCancellation()` between stages; a cancelled import leaves the
  library as it was.
- **The app owns the library's layout.** `Songs/<SongID>/`, the
  `uuidString` exactly, holds `stems-<uuid>/*.flac`, its mixes and what
  is kept beside it; anything else in the library is never listed. Its
  title, tags, length, tuning, tempo and which `stems-*` folder plays
  are in the journal (`SongRecord`), which import reaches through
  `ImportedSongs`, as Pipeline doesn't depend on the journal. The gain
  each track was stored at is in the track's own tags
  (`StemFiles.tag(_:storedAt:)`), never the journal, so a journal set
  aside loses none of it.
  ARCHITECTURE.md has the map.
- **A mix is named by `MixFileName`, and known by its variant.**
  `<title> - <label>[ - 120 BPM].<ext>`, the title made safe for a file
  name ("/" and ":" as "-", no leading ".") and shortened to fit 255
  bytes; a song's mixes are matched by their label and extension
  (`ExportVariant.names(_:fileExtension:)`), never their title, so a
  renamed song's mixes still count.
- **The model is verified before use.** Separation only ever loads a model
  `ModelStore` has installed and checked.

## Import's machines (`Import/`)

Each declared, as the root `CLAUDE.md` asks, and tested here rather than
through the Import screen, in the suites each names; `ImportUITests`
and `SeparatorUITests` check only the screen's glue.

- **`ImportQueue`: a song's modes** (`ImportQueueTests`,
  `ImportQueueCommandTests`, `ImportFailureTests`,
  `ArtworkAgainQueueTests`). `Status` (waiting, importing, stopping,
  imported, partly imported, saving its artwork, already in the
  library, stopped, failed) moves only by the queue's transitions, and
  what a mode needs travels in it: the progress while it imports, what
  was found once it is in. A song whose new tracks are in, but not all
  that goes with them, is partly imported, never stopped: the library
  isn't as it was. Its row offers Save Artwork Again only where that
  saves what is missing (`Unsaved.canTryAgain`): a song's artwork,
  from a file that still has it, not a new song's ready mark, which the
  journal's next look at the library writes. Save Artwork Again
  (`saveArtworkAgain`, the runner's and the importer's) writes only the
  cover, from the row's file, into the song `Unsaved.artwork` names, in
  the song's turn (`SongSaves`), never separating it again and never
  making its folder again (`ArtworkAgainTests`); not saved, the song is
  partly imported once more, saying why (`ArtworkFailure`). The
  person's commands (Stop, Don't Import, Remove from List, Import
  Again, Save Artwork Again) throw `Refusal` where they don't apply,
  as a row's button is pressed while its song moves on. What the
  import's work reports concerns only the song importing. Stop applies
  until saving begins, which is never stopped partway, and a song Stop
  was pressed for settles stopped, whatever it throws before its
  tracks are in.
  `Item.again` names the row's command: Import Again, or Separate Again
  for a song the library has. A song imported here is made again only
  from the note on its tracks that can't be read (`separateAgain`, from
  the row's own file; refused for any other, whose tracks would come
  out the same).
- **`ImportRunner`: a window's run** (`ImportRunnerTests`,
  `ImportRunnerModelTests`). Songs wait for the model, asking once to
  download it when it is missing or its download failed, and import one
  at a time while it stays ready, the Mac kept awake only while one
  imports. A model deleted as damaged, or one that won't start, leaves
  the songs after it waiting, not failing on it in turn: one already in
  line for its turn meets it `notReady` and goes back to waiting, as
  does the song that found it won't start. The run's modes are `Run`'s (idle, running,
  closed), and it ends with its window (`close()`): songs waiting stay
  unimported, and the song importing stops as Stop stops it, unless it
  is being saved. It takes a command's `Refusal` as nothing to do, but
  for Don't Import on a song begun as it was pressed, which it stops, as
  both say "not this song"; and Import Again on a song the library has
  come to have since it was listed (`noteInLibrary`) turns its row into
  Separate Again, which asks first (`AgainAnswer`). A song waiting that
  the library comes to have is left alone as its turn comes
  (`beginNext(songInLibrary:)`), never separated again unasked.
- **`SeparationModel`: the app's one model** (`Import/Model/`, beside
  its download's pace, as its tests are; `SeparationModelTests`,
  `SeparationModelLoadTests`; its download's time left,
  `DownloadPaceTests`). One instance for every window, so one
  download, which Pause in any window pauses. `State`'s transitions are
  declared beside it. The model is looked for on disk once, as the app
  starts, and the look leaves a download begun meanwhile going, and one
  paused or failed so. One separation runs at a time for the whole app
  (`Turns`): an import waits its turn, first come, first served, and the
  model loads within a turn, so once; stopped while it waits, an import
  leaves the line at once, and a load stopped passes the turn on, no
  fault of the model's. A load that fails checks the model's files
  (`verifying`, not ready, so no song begins on it): damaged
  (`ModelStore.isIntact`), it is deleted, to be downloaded again;
  whole, it is kept, as a download would bring the same bytes, and the
  song goes back to waiting (`notReady`), the model's box alone saying
  why. The model is then `wontStart`, not ready, until the person tries
  it again (`tryAgain()`), so every song waits rather than any failing;
  a folder found whole isn't read again that launch, but is looked for:
  gone, it is `missing`, to be downloaded again.
- **`ImportStaging`: tracks into place** (`ImportStagingTests`; the
  sweep, `ImportSweepTests`, `ImportSweepRunTests` and
  `MixesAsideSweepTests`; and
  `SongImporterTests` through the importer). Not a
  machine, but the steps a replacement takes, in *Assemble out of
  sight* above.

To add an import failure:

1. Add the case to `ImportFailure`, and map the error that means it in
   `init(_:)`: an error enum of the import's own is switched case by
   case, so its new case doesn't compile until it is mapped. Give the
   mapping a row in `ImportFailureTests.anImportsErrorSaysWhyItFailed`.
2. Write its sentence: for a file that can never be imported, in
   `refusal`, why and what to choose instead; otherwise in
   `whatToDo(naming:)`, what happened, then what to do, naming the
   row's own command (`again`), never a button the row doesn't have.
3. Decide `canTryAgain`, which also decides whether Clear Finished
   takes the song off.
4. Know where it is met: as a file is added (`ImportQueue.add`), which
   is shown, not announced, or thrown during the import, which the
   window announces (`ImportModel.ended`).
5. Show it in the Import screen's "Finished, every outcome" preview,
   and say it in `docs/design.md`, *Import*.

## Export (`Export/`)

The rules at the top are import's; export writes into each song's
`mixes/` folder by these.

- **Render out of sight, move in last.** Each mix is written to a hidden
  working file in `mixes/` (`.<UUID>.<ext>`), tagged, then moved in as
  the mix, replacing one there in one step; one another window's export
  moved in meanwhile is replaced, not a failure. A crash leaves only a
  hidden working file.
- **Resumable means repeatable.** Stop ends the export once the mix in
  hand is made; the mixes made stay, and exporting again makes only the
  rest (`SongExporter.Options.pending(for:)`), unless *Replace mixes already
  made* is chosen. A mix whose name gives a tempo the song no longer has is made,
  its audio the same: it is renamed and retagged for the tempo it has
  (`Options.retagged(for:)`), its audio copied as it is into a hidden
  working file (an M4A passed through, an MP3's ID3 tag replaced in
  front of its frames), moved in as the mix, and then its earlier name
  removed. A mix kept that was made before its song's cover was written
  (Choose Artwork…, a lookup) is given the cover the same way, under
  its own name (`Options.madeBeforeTheArtwork(of:)`,
  `SongExporter.Made.givenArtwork`), so a changed cover reaches every
  mix with no audio made again; one that can't be is named at the end
  (`Made.artworkNotPut`), and, still older than the cover, tried again
  by the next export (`ExportRetagTests`). Each song's cover is read
  from its folder as the export reaches it, never as the library listed
  it when the export began, and read again once its mixes are made: a
  cover chosen or found meanwhile is given to every mix the export made
  with the one before (`SongExporter.artworkChanged`,
  `ExportAsTheSongChangesTests`). A song separated again has
  every mix to make: its
  old ones went to the Trash with its old tracks, as import's rules
  above say (`SongExporterTests.aSongSeparatedAgainHasEveryMixToMakeAgain`).
- **Never a song's folder.** An export makes only `mixes/`: a song moved
  to the Trash as it exports stays gone (`SongExporter.Failure.songGone`),
  never brought back for the library to list.
- **Never a mix of other tracks.** The export knows the song's tracks by
  their folder's `FolderIdentity`, read as it begins, before each mix
  and after the last: separated again meanwhile, the mixes it made from
  the earlier tracks go to the Trash as "Earlier mixes of" the song, as
  import puts the song's own, or, on a disk without one, stay aside
  beside its mixes (`SongFolder.earlierMixes(in:)`); never kept as made
  (`SongExporter.Failure.songChanged`). Its `ExportFailure.songChanged`
  says where they went (`EarlierMixes`), so the sentence never names
  a Trash the disk hasn't got, or mixes none were made of. Like an importer, an exporter
  is handed its Trash, never given one by default, so a test's export
  can't reach the Mac's.
- **MP3 is LAME's, linked, never looked up.** `MP3Encoder` calls LAME
  through its C module (`internal import CLAME`, from the LAME package's
  dynamic `LAME` product), so the compiler checks every call; LAME stays
  its own library, embedded in the app, never in a static target
  (`Packages/PracticeKit/CLAUDE.md`, NOTICE). MP3 is always offered: the
  app can't launch without the library.
- **A mix's cover is JPEG or PNG** (`MixTags`), the pictures an MP3's
  tag takes (`MP3Encoder` throws `artworkRefused` for one LAME refuses,
  rather than leave it out unsaid) and an M4A's names. ImageIO reads a
  cover whole first, and every cover is made again from its picture,
  never copied: as JPEG, or PNG where it is partly clear, turned
  upright as it is stored to show and no larger than 1400 pixels a side
  (`CoverArt.converted`, `CoverArt.largestSide`, which says why). A
  file carries more than its picture (a JPEG's comments, a PNG's text,
  bytes after the image, its color profile's tags: it is drawn again
  in sRGB), and a library may keep a cover as it came,
  as builds before 0.5.1 kept a song file's. Every cover the library
  saves is made again too (`CoverArt.cover`): one a person chooses
  (Song › Choose Artwork…), a song file's as it is imported or saved
  again (Save Artwork Again), and one looked up online
  (`SecretInPicture`, `SongFileCoverTests`). LAME looks
  only at a cover's first bytes, so a picture read whole never meets
  its refusal. A cover of more pixels than any is read from
  (`CoverArt.mostPixels`) is refused before it is read, as one made to
  exhaust memory is a few kilobytes on the disk. A song file's artwork,
  one found online and a cover kept are read only as the kinds of
  picture those carry (`CoverArt.songFilePictures`), never through
  ImageIO's other decoders; a picture a person chooses from a file is
  read as any kind. A cover that isn't a picture ImageIO reads (only a
  JPEG's or a PNG's first bytes among them), or whose file the disk
  won't give, is left out of the song's mixes, which play the same,
  and the end says which (`SongExporter.Made.coverLeftOut`,
  `ExportReport.CoverLeftOut`, `ExportReport.notes`), as something to
  know, not a song that failed: Export Again wouldn't bring it. Only an MP3's and an M4A's mixes
  carry a cover; FLAC and WAV carry no tags, so nothing is left out of
  them, or said (`MixTags.carriesCover`; `ExportCoverTests`,
  `ExportCoverLeftOutTests`).
- **A failure names its cause.** `ExportFailure` says a full disk, a
  folder that can't be written in, a song gone or a mixes folder that
  can't be read apart, each with what to do, from whatever Core Audio or
  the file system threw; one song's failure doesn't stop the rest. A song
  failing partway throws `SongExporter.Interrupted`, saying how many of
  its mixes were made and kept: the runner counts them, and takes its
  unmade ones off the whole export's count (`ExportRun.settle`), so the
  bar never goes back.

The machines:

- **The export sheet and its run** (`Export/ExportRun.swift`): where the
  Export Practice Mixes sheet is (`Sheet`: `open`, `closed`, or
  `putAway` by Quit), and its mode: `choosing`,
  `exporting(progress)`, `stopping(progress)` until the mix in hand is
  made, or `finished(report, mixes:)`, kept as it was while closed, so
  the sheet doesn't change as it slides away. Each transition switches
  over every mode. A many-song export's end copies its mixes into one
  folder (`ExportRun.Mixes.ofSongs`, `MixesCopy`): not copied, copying,
  stopping, copied, and again; the sheet stays open
  while it copies.
  An end where songs failed, or that Stop ended, offers Export Again
  (`offersExportAgain`, `startAgain`): the songs that failed, the one
  stopped in hand and those never reached, in order, as they are now in
  the window's library (`exportAgain(current:)`; one gone since is said
  gone), with the same choices, only what they miss made: the mixes the
  export made are kept by name even where it replaces those made before
  (`SongExporter.Options.keeps`, from `Made.files` and
  `Interrupted.kept`). A copy after a Stop leaves out the songs never
  reached, whose mixes weren't made, and names them.
  Export is refused off the choices, closing while an export or a copy
  runs or stops, and a copy with none to make, all ruled out by the
  sheet's buttons (the
  app reports a refusal with `Mistake.report`); opening it while an
  export runs shows the export, and a song reached, mixes counted or an
  end with none running change nothing. While an export or a copy of
  its mixes runs or stops (`isWorking`), the sheet can't close, and it
  refuses Quit, as a sheet does on a Mac: ⌘Q, the Dock's Quit and a
  logout beep, unasked, and the work goes on. So does every other
  window's export sheet meanwhile (the app's `QuitSaves.anExportWorks`):
  a Quit one sheet refuses first closes every sheet that doesn't refuse
  it, and, never asked, the app has nothing to bring an end back by
  (`QuitUITests`, two windows). On the choices or an end,
  Quit closes the sheet and goes on, losing nothing, as the mixes are
  on disk. SwiftUI closes it as Quit begins, before Quit asks anything,
  so the sheet is put away (`Sheet.putAway`), not closed: Quit
  cancelled, a question answered to stay, brings it back as it was, an
  end's report and Export Again kept (`bringBack()`, which the app's
  `QuitSaves.mayQuit` calls on each window's export as it answers to
  stay), and so does opening it meanwhile; closed by its buttons, it
  opens on the choices (`ExportRunQuitTests`). So the sheet's buttons
  call `close()`, never SwiftUI's `dismiss`, which goes through the
  sheet's binding and would put it away instead: only Quit closes it
  there. Stop is a command that Stop's button rules out with nothing
  to stop, so it's refused then (`nothingToStop`), and the app reports
  it, as it does Export's. Tests: `ExportRunTests`,
  `ExportRunCopyTests`.
- **`ExportRunner`: a window's export.** Holds the run and its task:
  the songs in order, each with its options adapted to its tuning, a
  song's failure listed while the rest go on, Stop, and where the mixes
  are: one song's folder for Show in Finder, none when it has none, or
  many songs', which Copy Mixes To… copies off the main actor, each
  song's into a folder named for it, each mix whole (a hidden working
  file, then moved in), never over anything there: the same mix there
  is left, any other file of its name kept and the mix moved in beside
  it, numbered, and a song's folder it made and couldn't use removed
  only if empty (`rmdir`). A mix moves in only where nothing is, in the
  move itself (`RENAME_EXCL`), or, on a disk that can't refuse there,
  as a USB stick's exFAT can't, checked just before
  (`MixesCopyExFATTests`, on a real exFAT disk image: `just
  test-disk-images`). On the choices, every mix made, the plan names
  them alike (`ExportPlan.madeMixes`), and Copy Mixes To… runs the
  export first (`copyMixes(of:options:counted:into:)`), so one button
  and one copy serve both. The app's `ExportModel` keeps only the window's side: the
  choices, the count of what they make, and the sheet's buttons. Tests:
  `ExportRunnerTests`, `ExportFailureTests`, `ExportAgainTests`,
  `MixesCopyTests`, `MixesCopyNeverReplacesTests`, `MadeMixesOfferTests`;
  UI tests: `ExportUITests`, and
  `QuitUITests` for Quit meeting the sheet.
