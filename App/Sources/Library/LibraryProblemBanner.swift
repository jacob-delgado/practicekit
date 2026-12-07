import Library
import SwiftUI

/// Says what couldn't be done in the library, and offers the way out:
/// Try Again for failed work, and the library folder's setting for a
/// journal that didn't open. Shown in every window above the player bar;
/// nothing when all is well.
struct LibraryProblemBanner: View {
    let problems: LibraryProblems
    /// Shows the Library pane, where the library folder is chosen, when the
    /// banner is inside Settings; nil to open Settings.
    var showLibrary: (() -> Void)?
    @Environment(\.openSettings) private var openSettings
    @AppStorage(AppSettings.settingsPane) private var settingsPane = SettingsView.Pane.general

    var body: some View {
        if let message = problems.message {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .accessibilityHidden(true)
                Text(message)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if problems.canTryAgain {
                    Button("Try Again") { problems.tryAgain() }
                }
                if problems.isNotOpened {
                    if let showLibrary {
                        Button("Show Library Settings", action: showLibrary)
                    } else {
                        Button("Open Library Settings…") {
                            settingsPane = .library
                            openSettings()
                        }
                    }
                }
                Button("Dismiss", systemImage: "xmark") { problems.dismiss() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Dismiss")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.yellow.opacity(0.15))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Library problem")
        }
    }
}

#Preview("A save that failed") {
    let problems = LibraryProblems()
    problems.attempt(.notSaved("your goal")) { throw CocoaError(.fileWriteOutOfSpace) }
    return LibraryProblemBanner(problems: problems).frame(width: 760)
}

#Preview("A journal that didn't open") {
    let problems = LibraryProblems()
    problems.noteNotOpened()
    return LibraryProblemBanner(problems: problems).frame(width: 760)
}
