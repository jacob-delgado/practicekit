import Pipeline
import SwiftUI

/// The window's "Download the instrument separator?" question, asked once
/// an import needs the separator and it is missing. It comes with no
/// action of the person's, so it waits until the window shows no sheet
/// (``SheetInWindow``).
struct AsksToDownload: ViewModifier {
    @Bindable var imports: ImportModel
    /// Whether the window shows a sheet, which the question waits for.
    let sheet: SheetInWindow
    /// Whether the question shows: asked, once no other sheet was in front.
    @State private var isAsking = false

    func body(content: Content) -> some View {
        content
            .alert(Self.question, isPresented: $isAsking) {
                // Each answer puts the question away as it is pressed: the
                // alert is a sheet in front until it has gone, and the
                // question still asked as it went would come up again.
                Button(Self.download(imports.separation.downloadSize)) {
                    imports.isAskingToDownload = false
                    imports.downloadModel()
                }
                Button(Self.notNow, role: .cancel) { imports.isAskingToDownload = false }
            } message: {
                Text(Self.explanation)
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
        imports.isAskingToDownload && !sheet.isShowing
    }

    /// The question, naming the separator as Settings › Library names it:
    /// "separation model" was jargon.
    static let question = "Download the instrument separator?"

    /// What the separator does, what downloading it costs, and what Not
    /// Now leaves waiting, as the rows say "Waiting for the instrument
    /// separator". Never "a guitar track": Guitar & Other holds the rest.
    static let explanation =
        "The separator splits each song into drums, bass, vocals, and Guitar & Other, so you "
        + "can turn each up or down. It downloads once, in a few minutes, and you can practice "
        + "meanwhile. Until it's downloaded, your songs wait to import. Songs are separated on "
        + "this Mac: no song's audio is ever uploaded."

    /// The answer that downloads it, `size` in all.
    static func download(_ size: String) -> String { "Download \(size)" }

    /// The answer that leaves it for later.
    static let notNow = "Not Now"
}

#if DEBUG
    #Preview("The separator's download, asked") {
        AlertWords(
            title: AsksToDownload.question, message: AsksToDownload.explanation,
            buttons: [
                AsksToDownload.download(SeparationModel(showing: .missing).downloadSize),
                AsksToDownload.notNow,
            ])
    }
#endif
