# Pipeline (`Sources/Pipeline/`)

Import (separate a song into the library) and, later, export (render
practice mixes). Everything here writes into the user's library, so the
rules are about never leaving it half-written.

- **Assemble out of sight, move in last.** Work happens in a hidden folder
  under the library (`.importing/`); the scanner skips hidden folders. A song
  appears only when its finished stems are moved into place.
- **Resumable means repeatable.** A song with all four stems is already
  imported (`SongImporter.isImported`); running again skips it. A song with
  missing stems is redone whole.
- **Cancellation stops before writing.** Long work checks
  `Task.checkCancellation()` between stages; a cancelled import leaves the
  library as it was.
- **Keep the script's layout.** `<song>/stems/*.flac` + `headroom.json`,
  `<song>/info.json` (`bpm`, `tuning`, other keys preserved). ARCHITECTURE.md
  has the map; an existing library must keep opening as-is.
- **The model is verified before use.** Separation only ever loads a model
  `ModelStore` has installed and checked.
