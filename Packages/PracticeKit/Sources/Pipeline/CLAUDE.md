# Pipeline (`Sources/Pipeline/`)

Import (separate a song into the library) and, later, export (render
practice mixes). Everything here writes into the user's library, so the
rules are about never leaving it half-written.

- **Assemble out of sight, move in last.** Work happens in a hidden folder
  under the library (`.importing/<launch>/<import>`); the scanner skips
  hidden folders. A song appears only when its finished stems are moved
  into place. Tracks made again replace a song's own only once whole:
  the old are moved aside, the new moved in, and only then the old
  deleted (`ImportStaging`), so a failure or a crash leaves the old or
  the new, never neither. A window opening its library sweeps what an
  earlier run of the app left (`SongImporter.sweepEarlierLaunches()`),
  putting tracks caught aside back, and never touches this run's.
- **Resumable means repeatable.** A song with all four stems is already
  imported (`SongImporter.songInLibrary(from:)`); running again skips it. A song with
  missing stems is redone whole.
- **A name is not a song.** A file is the song already in its folder only
  when it is as long, measured by its tracks, or, once they are deleted or
  damaged, by the length its `info.json` keeps. A song that can't be told
  apart either way (from before the length was kept) may be the file's, so
  it is asked about (Import Again) before its folder is used, unless a
  later folder of the name certainly holds the song. A file that can't be
  measured is no song's, a folder of songs is never imported into, and
  the folder is decided as an import begins; as it ends, a folder free
  then that another import has filled with a different song is given up
  for the next free one. Another song of the name goes beside it as
  "Name 2", never over it.
- **Cancellation stops before writing.** Long work checks
  `Task.checkCancellation()` between stages; a cancelled import leaves the
  library as it was.
- **Keep the script's layout.** `<song>/stems/*.flac` + `headroom.json`,
  `<song>/info.json` (`bpm`, `tuning`, other keys preserved). ARCHITECTURE.md
  has the map; an existing library must keep opening as-is.
- **The model is verified before use.** Separation only ever loads a model
  `ModelStore` has installed and checked.

## Import's machines (`Import/`)

Each declared, as the root `CLAUDE.md` asks, and tested here rather than
through the Import screen.

- **`ImportQueue`: a song's modes.** `Status` (waiting, importing,
  stopping, imported, already in the library, stopped, failed) moves only
  by the queue's transitions, and what a mode needs travels in it: the
  progress while it imports, what was found once it is in. The person's
  commands (Stop, Don't Import, Import Again) throw `Refusal` where they
  don't apply, as a row's button is pressed while its song moves on;
  `ImportRunner` takes that as nothing to do, but for Don't Import on a
  song begun as it was pressed, which it stops, as both say "not this
  song". Import Again on a song the library has come to have since it
  was listed (`noteInLibrary`) turns its row into Separate Again, which
  asks first. What the import's work reports
  concerns only the song importing. Stop applies until saving begins,
  which is never stopped partway, and a song Stop was pressed for
  settles stopped, whatever its work throws.
- **`SeparationModel`: the app's one model.** One instance for every
  window, so one download, which Pause in any window pauses, and one
  separation at a time for the whole app (`Turns`): an import waits its
  turn, first come, first served, and the model loads within a turn, so
  once. Stopped while it waits, an import leaves the line at once; a
  load stopped passes the turn on. `State`'s transitions are
  declared beside it: the model is looked for on disk once, as the app
  starts, and the look leaves a download begun meanwhile going, and one
  paused or failed so; a
  load that fails puts the model aside only when its files fail the
  store's check (`ModelStore.isIntact`), as a download would bring a
  whole one's bytes again, and a whole one is kept, the song saying the
  separator couldn't start; the model isn't ready while it is checked
  (`verifying`) or removed, so no song begins on it;
  and a load stopped by Stop is no fault of the model's.
- **`ImportRunner`: a window's run.** Songs wait for the model, asking
  once to download it when it is missing, and import one at a time while
  it stays ready, the Mac kept awake only while one imports. A model put
  aside leaves the songs after it waiting, not failing on it in turn. The
  run's modes are `Run`'s (idle, running, closed), and it ends with its
  window (`close()`): songs waiting stay unimported, and the song
  importing stops as Stop stops it, unless it is being saved.

To add an import failure:

1. Add the case to `ImportFailure`, and map the error that means it in
   `init(_:)`: an error enum of the import's own is switched case by
   case, so its new case doesn't compile until it is mapped. Give the
   mapping a row in `ImportFailureTests.anImportsErrorSaysWhyItFailed`.
2. Write its sentence in `explanation(naming:)`: what happened, then
   what to do, naming the row's own command (`again`), never a button
   the row doesn't have.
3. Decide `canTryAgain`, which also decides whether Clear Finished
   takes the song off.
4. Know where it is met: as a file is added (`ImportQueue.add`), which
   is shown, not announced, or thrown during the import, which the
   window announces (`ImportModel.ended`).
5. Show it in the Import screen's "Finished, every outcome" preview,
   and say it in `docs/design.md`, *Import*.
