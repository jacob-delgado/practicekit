#if DEBUG
    import Foundation
    import Library
    import Pipeline

    /// Exporting under UI test, held: `PRACTICEKIT_UI_TEST_EXPORT=held`
    /// holds the first song's mix in hand until Stop, then eight seconds
    /// more, as a long song's mix outlasts Stop, so a test reads the
    /// export running, then stopping, as long as it needs. The export,
    /// its sheet and Stop are the app's own (``ExportRunner``); only
    /// making a song's mixes is a stand-in, which writes nothing.
    /// `copying` opens the sheet on a copy of many songs' mixes running,
    /// which copies nothing, for Quit to meet; `copying-uncounted` on one
    /// still listing them, before its first count.
    @MainActor
    enum UITestExport {
        static let variable = "PRACTICEKIT_UI_TEST_EXPORT"

        /// The runner the test asks for; nil when it asks for none.
        static func heldRunner(library: LibraryLocation) -> ExportRunner? {
            switch ProcessInfo.processInfo.environment[variable] {
            case "held": heldExport(library: library)
            case "copying":
                copying(
                    MixesCopy.Progress(song: "Song A", copied: 21, total: 112), library: library)
            case "copying-uncounted": copying(MixesCopy.Progress(), library: library)
            default: nil
            }
        }

        /// A sheet open on a copy of 112 mixes running, come to `progress`.
        private static func copying(
            _ progress: MixesCopy.Progress, library: LibraryLocation
        ) -> ExportRunner {
            var made = ExportReport()
            made.add(filesMade: 112)
            return ExportRunner.showing(
                .finished(made, mixes: .ofSongs(.copying(progress))), library: library)
        }

        /// An export whose first song's mix is held until Stop.
        private static func heldExport(library: LibraryLocation) -> ExportRunner {
            ExportRunner(library: library) { _, _, _ in
                do {
                    try await Task.sleep(for: .seconds(600))
                } catch {
                    // Stopped: the mix in hand goes on a while.
                }
                // A task of its own, which Stop has no way to cancel.
                _ = await Task { try await Task.sleep(for: .seconds(8)) }.result
                throw CancellationError()
            }
        }
    }
#endif
