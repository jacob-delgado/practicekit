# Pipeline (`Sources/Pipeline/`)

Import (separate a song into the library) and, later, export (render
practice mixes). Everything here writes into the user's library, so the
rules are about never leaving it half-written.

- **Assemble out of sight, move in last.** Work happens in a hidden folder
  under the library (`.importing/`); the scanner skips hidden folders. A song
  appears only when its finished stems are moved into place.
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
