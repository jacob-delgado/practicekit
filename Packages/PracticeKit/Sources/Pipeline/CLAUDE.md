# Pipeline (`Sources/Pipeline/`)

Import (separating a song into the library) and export (practice mixes,
in `Export/`) write into the person's library, so these rules keep it
whole: never half-written, never a file deleted that isn't the
pipeline's own. How each part works is in its doc comments.

## Import

- **Assemble out of sight, move in last.** An import writes only in its
  working folder, `.importing/<Mac>/<launch>/<import>`, which the scanner
  never reads. A new song appears by one move of its whole folder into
  `Songs/<SongID>/`, between the journal's `begin` and `finish`. Tracks
  made again move in beside the song's own, which play on; the journal
  names the new (`updateFound`); only then are the old deleted. A failure
  before takes the new back out, so the song keeps its old tracks or its
  new, never neither (`ImportStaging`, `ImportStagingTests`).
- **A song's mixes go with the tracks they were made from.** Before new
  tracks move in, the song's `mixes/` is put aside, noted in the working
  folder (`MixesAside`) for a sweep after a crash; it goes to the Trash
  once the journal names the new tracks, back if it doesn't, and stays
  aside on a disk without a Trash. An export checks the tracks before
  each mix and after the last, and never keeps a mix of tracks replaced
  meanwhile as made.
- **A song is saved in its turn** (`SongSaves`), app-wide, as each window
  imports apart: replacing its tracks (`Turn.tracks(of:)`), as two at
  once would each delete the other's new tracks as old; and saving a new
  song, by its file's own title, never as numbered
  (`Turn.newSong(titled:in:)`), as two at once would make it twice. The
  turn spans the working folder, made to cleared. It isn't the
  separation's turn (`Turns`), which passes before saving.
- **Stop reaches an import until it saves; saving is never stopped
  partway.** An import reports `saving` only once its turn comes, so
  Stop reaches one still waiting (`WaitingTurnTests`). Stopped or failed
  means the library is as it was: a song whose new tracks are in, but
  not all that goes with them, is partly imported, never stopped.
- **Never a song's folder, but a new song's.** A replacement, Save
  Artwork Again and an export write only into a song's folder that is
  there: a song moved to the Trash meanwhile stays gone, never made
  again for the library to list.
- **The sweep deletes only this Mac's imports that have ended**
  (`ImportSweep`). It never touches an import still going: this run's
  are in use, another run's hold a `flock` on `launch.lock`. Another
  Mac's or another build's working folders are left a week, as one may
  be importing still, through days asleep, then go to the Trash whole,
  never deleted; so do tracks an earlier build set aside. A folder that
  can't be listed is left alone (`ImportSweepTests`,
  `ImportSweepRunTests`, `MixesAsideSweepTests`,
  `EarlierTracksTrashTests`). *Known limit:* a build that lays out
  `.importing` differently, run on the same Mac and library after this
  one (a downgrade, a bisect), may delete this one's working folders as
  its own; give such a build a library of its own.
- **Importers and exporters are handed their Trash**, never given one by
  default, so a test can't reach the Mac's.
- **Separation loads only a model `ModelStore` installed and checked.**

To add an import failure, follow the compiler through `ImportFailure`'s
switches, then give it a row in
`ImportFailureTests.anImportsErrorSaysWhyItFailed`. Its `canTryAgain`
also decides whether Clear Finished takes the song off
(`ImportQueue.Status.isFinished`). Show it in the Import screen's
"Finished, every outcome" preview, and say it in `docs/design.md`,
*Import*.

## Export

- **Render out of sight, move in last.** Every mix written, whether made,
  renamed for the song's tempo now or given its new cover, goes to a
  hidden working file beside it (`.<UUID>.<ext>`), then moves in as the
  mix in one step; a crash leaves only a hidden file.
- **Copy Mixes To… replaces nothing** in the folder the person chose: a
  mix moves in only where nothing is, in the move itself (`RENAME_EXCL`),
  or, on a disk that can't refuse there (exFAT), checked just before
  (`MixesCopyNeverReplacesTests`; `MixesCopyExFATTests`, on a real exFAT
  disk image, runs only in `just test-disk-images`).
- **A mix's cover is made by `CoverArt`**, never copied from a file's
  bytes or decoded elsewhere: mixes go to other people.
- **The export sheet's buttons call `close()`, never SwiftUI's
  `dismiss`.** SwiftUI closes the sheet only as Quit begins, which puts
  it away (`ExportRun.Sheet.putAway`) for a cancelled Quit to bring
  back; `dismiss` would put it away too (`ExportRunQuitTests`).
