import SwiftUI

/// The window's "Download the instrument separator?" question, asked once
/// an import needs the separator and it is missing. It comes with no
/// action of the person's, so it waits until no sheet is in front: one
/// asked for under another sheet would stay asked for, and come up as
/// that one closed, or keep it from closing (``SheetInFront``).
struct AsksToDownload: ViewModifier {
    @Bindable var imports: ImportModel
    /// Whether the question shows: asked, once no other sheet was in front.
    @State private var isAsking = false

    func body(content: Content) -> some View {
        content
            // Named as Settings › Storage names it: "separation model" was
            // jargon. Never "a guitar track": Guitar & Other holds the rest.
            .alert("Download the instrument separator?", isPresented: $isAsking) {
                // Each answer puts the question away as it is pressed: the
                // alert is a sheet in front until it has gone, and the
                // question still asked as it went would come up again.
                Button("Download \(imports.separation.downloadSize)") {
                    imports.isAskingToDownload = false
                    imports.downloadModel()
                }
                Button("Not Now", role: .cancel) { imports.isAskingToDownload = false }
            } message: {
                Text(
                    "The separator splits each song into drums, bass, vocals, and Guitar & Other, so you can turn each up or down. It downloads once, in a few minutes, and you can practice meanwhile. Songs are separated on this Mac: no song's audio is ever uploaded."
                )
            }
            .onChange(of: isDue, initial: true) { _, due in
                if due { isAsking = true }
            }
            // The question goes unanswered once another window downloads
            // the separator, as the run stops asking.
            .onChange(of: imports.isAskingToDownload) { _, asked in
                if !asked { isAsking = false }
            }
    }

    /// Whether the question is asked and nothing is in front of the
    /// window to wait for.
    private var isDue: Bool {
        imports.isAskingToDownload && !SheetInFront.shared.isShowing
    }
}
