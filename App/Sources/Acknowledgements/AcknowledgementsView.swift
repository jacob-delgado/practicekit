import Acknowledgements
import SwiftUI

/// Help › Acknowledgements: each component PracticeKit ships or downloads,
/// as its NOTICE lists it, with the full text of each of its licenses,
/// read from the app's own Contents/Resources/Licenses, so the window and
/// the texts the app ships can't disagree.
struct AcknowledgementsWindow: View {
    @State private var reading: Result<Acknowledgements, any Error>?

    var body: some View {
        Group {
            switch reading {
            case .success(let acknowledgements):
                AcknowledgementsView(acknowledgements: acknowledgements)
            case .failure:
                AcknowledgementsMissingView()
            case nil:
                Color.clear
            }
        }
        .frame(minWidth: 880, minHeight: 420)
        .task { reading = Result { try Acknowledgements.read(from: Self.licenses) } }
    }

    /// The app's Contents/Resources/Licenses, which its build copies NOTICE
    /// and the license texts into.
    private static var licenses: URL {
        Bundle.main.bundleURL.appending(
            path: "Contents/Resources/Licenses", directoryHint: .isDirectory)
    }
}

extension AcknowledgementsWindow {
    /// The window's scene's ID.
    static let windowID = "acknowledgements"
}

/// The components in a sidebar, and the one chosen beside it.
struct AcknowledgementsView: View {
    let acknowledgements: Acknowledgements
    @State private var chosen: Acknowledgement.ID?

    init(acknowledgements: Acknowledgements) {
        self.acknowledgements = acknowledgements
        _chosen = State(initialValue: acknowledgements.components.first?.id)
    }

    var body: some View {
        NavigationSplitView {
            List(acknowledgements.components, selection: $chosen) { component in
                Text(component.title)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        } detail: {
            if let component = acknowledgements.components.first(where: { $0.id == chosen }) {
                AcknowledgementView(component: component)
                    .navigationSplitViewColumnWidth(min: AcknowledgementView.width, ideal: 720)
            }
        }
    }
}

/// One component: what the NOTICE says of it, where its source is, and
/// each of its licenses in full, every word selectable.
private struct AcknowledgementView: View {
    let component: Acknowledgement

    /// Wide enough for the 80 columns license texts and the NOTICE are
    /// wrapped to, in the body's fixed-width face (0.6 em a character at
    /// 13 points), with the padding: narrower, each line wraps again.
    static let width: CGFloat = 680

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(component.title).paneTitleStyle()
                if let source = component.source {
                    LabeledContent("Source") {
                        Link(
                            source.host().map { $0 + source.path() } ?? source.absoluteString,
                            destination: source)
                    }
                }
                // As the NOTICE and the licenses have them: wrapped, and
                // some laid out, for a fixed-width face.
                Text(component.about).font(.body.monospaced())
                ForEach(Array(component.licenseTexts.enumerated()), id: \.offset) { _, license in
                    Divider()
                    Text(license).font(.body.monospaced())
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .id(component.id)
    }
}

/// What the window says if the app's license texts can't be read: a
/// damaged copy of the app, which downloading it again mends.
private struct AcknowledgementsMissingView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        EmptyStateView(
            title: "Acknowledgements Missing",
            symbol: "doc.questionmark",
            message: "This copy of PracticeKit is missing its license texts. "
                + "Download PracticeKit again, or read them on GitHub.",
            actions: [
                .init(title: "Read on GitHub") {
                    if let notice = URL(string: Self.notice) { openURL(notice) }
                }
            ]
        )
    }

    private static let notice = "https://github.com/jacob-delgado/practicekit/blob/main/NOTICE"
}

/// Help › Acknowledgements.
struct AcknowledgementsCommand: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .help) {
            Button("Acknowledgements") { openWindow(id: AcknowledgementsWindow.windowID) }
        }
    }
}

#if DEBUG
    #Preview("Acknowledgements", traits: .fixedLayout(width: 960, height: 680)) {
        AcknowledgementsView(acknowledgements: .preview)
    }

    #Preview("Acknowledgements, dark", traits: .fixedLayout(width: 960, height: 680)) {
        AcknowledgementsView(acknowledgements: .preview)
            .preferredColorScheme(.dark)
    }

    #Preview("A long license", traits: .fixedLayout(width: 960, height: 680)) {
        AcknowledgementsView(acknowledgements: Acknowledgements(components: [.longLicense]))
    }

    #Preview("Missing", traits: .fixedLayout(width: 880, height: 420)) {
        AcknowledgementsMissingView()
    }

    extension Acknowledgements {
        fileprivate static let preview = Acknowledgements(components: [
            Acknowledgement(
                name: "Widget", version: "2.0.0", license: "MIT", supplier: "Acme",
                source: URL(string: "https://github.com/acme/widget"),
                about: """
                    Copyright (c) 2025 Acme. MIT License.
                    Draws the widgets. A Swift package dependency, pinned
                    exactly in Packages/PracticeKit/Package.swift.
                    """,
                licenseTexts: [Acknowledgement.mitLicense]),
            Acknowledgement(
                name: "Big Model", version: nil, license: "MIT", supplier: "Acme",
                source: URL(string: "https://huggingface.co/acme/big-model"),
                about: "Downloaded once, with your permission.", licenseTexts: []),
        ])
    }

    extension Acknowledgement {
        fileprivate static let longLicense = Acknowledgement(
            name: "A Component With A Long Name And Several Licenses", version: "12.3.45",
            license: "MIT AND BSD-2-Clause", supplier: "Acme",
            source: URL(string: "https://example.org/a/long/path/to/the/component/source.tar.gz"),
            about: "Copyright (c) 2025 Acme.",
            licenseTexts: Array(repeating: mitLicense, count: 6))

        fileprivate static let mitLicense = """
            MIT License

            Permission is hereby granted, free of charge, to any person obtaining a copy
            of this software and associated documentation files (the "Software"), to deal
            in the Software without restriction, including without limitation the rights
            to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
            copies of the Software, and to permit persons to whom the Software is
            furnished to do so, subject to the following conditions:

            The above copyright notice and this permission notice shall be included in all
            copies or substantial portions of the Software.
            """
    }
#endif
