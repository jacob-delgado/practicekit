import SwiftUI

/// The main window. Until songs can be imported it shows the empty library.
struct LibraryWindow: View {
    var body: some View {
        EmptyLibraryView()
            .frame(minWidth: 640, minHeight: 420)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A labeled container: VoiceOver announces where the user is, and the
            // texts inside stay individually readable.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Library")
            .navigationTitle("Library")
    }
}

/// The HIG empty-state layout (symbol, title, explanation), built from plain
/// views rather than `ContentUnavailableView`: that view renders the symbol inside
/// the title's accessibility element, which fails the contrast audit.
private struct EmptyLibraryView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No Songs Yet")
                .font(.title2.bold())
            // Primary, not secondary: the secondary gray falls just short of the
            // accessibility audit's contrast minimum for body-size text.
            Text("Songs you add to your library appear here.")
        }
        .multilineTextAlignment(.center)
        .padding()
    }
}

#Preview {
    LibraryWindow()
}
