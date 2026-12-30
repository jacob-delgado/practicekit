import Acknowledgments
import SwiftUI
import os

/// Help › Acknowledgments: each component PracticeKit ships or downloads,
/// as its NOTICE lists it, with the full text of each of its licenses,
/// read from the app's own Licenses folder, so the window and the texts
/// the app ships can't disagree.
struct AcknowledgmentsWindow: View {
    @State private var reading: Result<Acknowledgments, any Error>?

    var body: some View {
        Group {
            switch reading {
            case .success(let acknowledgments):
                AcknowledgmentsView(acknowledgments: acknowledgments)
            case .failure:
                AcknowledgmentsMissingView()
            case nil:
                Color.clear
            }
        }
        .frame(minWidth: 880, minHeight: 420)
        .task {
            let read = Result { try Acknowledgments.read(in: .main) }
            if case .failure(let error) = read { Self.log(error) }
            reading = read
        }
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "PracticeKit", category: "Acknowledgments")

    /// Says why the texts couldn't be read, for whoever's NOTICE edit or
    /// build broke them: a file by its place in the app, never by the
    /// app's own path, which can name the person's home folder.
    private static func log(_ error: any Error) {
        switch error {
        case AcknowledgmentsError.unreadable(let file):
            let app = Bundle.main.bundleURL.path(percentEncoded: false)
            let path = file.path(percentEncoded: false)
            let inTheApp =
                path.hasPrefix(app) ? String(path.dropFirst(app.count)) : file.lastPathComponent
            logger.error("Acknowledgments: can't read \(inTheApp, privacy: .public)")
        case AcknowledgmentsError.noComponents:
            logger.error("Acknowledgments: the NOTICE lists no component")
        default:
            logger.error(
                "Acknowledgments: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}

extension AcknowledgmentsWindow {
    /// The window's scene's ID.
    static let windowID = "acknowledgments"
}

/// The components in a sidebar, and the one chosen beside it.
struct AcknowledgmentsView: View {
    let acknowledgments: Acknowledgments
    @State private var chosen: Acknowledgment.ID?
    @FocusState private var listTakesKeys: Bool

    init(acknowledgments: Acknowledgments) {
        self.acknowledgments = acknowledgments
        _chosen = State(initialValue: acknowledgments.components.first?.id)
    }

    var body: some View {
        NavigationSplitView {
            List(acknowledgments.components, selection: chosenOrKept) { component in
                Text(component.title)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
            .focused($listTakesKeys)
            // The arrow keys choose a component as the window opens, as in
            // any Mac sidebar. The window becomes key before the NOTICE is
            // read, with no list yet to give the keys to, so the list takes
            // them once it is there.
            .task { listTakesKeys = true }
        } detail: {
            if let component = acknowledgments.components.first(where: { $0.id == chosen }) {
                AcknowledgmentView(component: component)
                    .navigationSplitViewColumnWidth(min: AcknowledgmentView.width, ideal: 720)
            }
        }
    }
}

extension AcknowledgmentsView {
    /// The chosen component, kept when a ⌘-click on its row would choose
    /// none and leave the detail blank.
    fileprivate var chosenOrKept: Binding<Acknowledgment.ID?> {
        Binding(get: { chosen }, set: { if let new = $0 { chosen = new } })
    }
}

/// One component: where its source is and its license, then what the
/// NOTICE says of it and each of its licenses in full, in a text view the
/// keys page through and Edit › Find searches.
private struct AcknowledgmentView: View {
    let component: Acknowledgment
    @State private var finder = LicenseTextFinder()

    /// Wide enough for the 80 columns license texts and the NOTICE are
    /// wrapped to, in the body's fixed-width face (0.6 em a character at
    /// 13 points), with the text view's margins and scroll bar:
    /// narrower, each line wraps again.
    static let width: CGFloat = 680

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(component.title).paneTitleStyle()
                if let source = component.source {
                    LabeledContent("Source") {
                        Link(
                            source.host().map { $0 + source.path() } ?? source.absoluteString,
                            destination: source)
                    }
                }
                // As an SPDX expression, the form a license is named by
                // where it is set down: plain words would be a guess.
                LabeledContent("License", value: component.license)
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 12)
            Divider()
            LicenseTextView(
                text: text, label: "\(component.name)'s notice and licenses", finder: finder)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusedSceneValue(\.findInFront, FindInFront { finder.showFindBar() })
        .focusedSceneValue(
            \.matchesInFront,
            MatchesInFront(next: { finder.findNext() }, previous: { finder.findPrevious() })
        )
        .id(component.id)
    }

    /// What the NOTICE says of it, then each license, as the NOTICE and
    /// the licenses have them, two blank lines apart.
    private var text: String {
        ([component.about] + component.licenseTexts)
            .map { $0.trimmingCharacters(in: .newlines) }
            .joined(separator: "\n\n\n")
    }
}

/// What the window says if the app's license texts can't be read: a
/// damaged copy of the app, which downloading it again mends, and the
/// NOTICE of this version, at its tag, to read meanwhile.
private struct AcknowledgmentsMissingView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        EmptyStateView(
            title: "Acknowledgments Missing",
            symbol: "doc.questionmark",
            message: "This copy of PracticeKit is missing its license texts. "
                + "Download PracticeKit again, or read what it uses on GitHub.",
            actions: [
                .init(title: "Download PracticeKit") { open(Self.releases) },
                .init(title: "Read on GitHub") { open(Self.notice) },
            ]
        )
    }

    private func open(_ address: String) {
        if let url = URL(string: address) { openURL(url) }
    }

    private static let repository = "https://github.com/jacob-delgado/practicekit"
    private static let releases = repository + "/releases/latest"

    /// This version's NOTICE, at the tag it was released from.
    private static var notice: String {
        let version =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return repository + "/blob/" + (version.map { "v\($0)" } ?? "main") + "/NOTICE"
    }
}

/// Help › Acknowledgments.
struct AcknowledgmentsCommand: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .help) {
            // Last in Help, in a group of its own: it is about the app,
            // not help with it.
            Divider()
            Button("Acknowledgments") { openWindow(id: AcknowledgmentsWindow.windowID) }
        }
    }
}

#if DEBUG
    #Preview("Acknowledgments", traits: .fixedLayout(width: 960, height: 680)) {
        AcknowledgmentsView(acknowledgments: .preview)
    }

    #Preview("Acknowledgments, dark", traits: .fixedLayout(width: 960, height: 680)) {
        AcknowledgmentsView(acknowledgments: .preview)
            .preferredColorScheme(.dark)
    }

    #Preview("A long license", traits: .fixedLayout(width: 960, height: 680)) {
        AcknowledgmentsView(acknowledgments: Acknowledgments(components: [.longLicense]))
    }

    #Preview("Missing", traits: .fixedLayout(width: 880, height: 420)) {
        AcknowledgmentsMissingView()
    }

    extension Acknowledgments {
        fileprivate static let preview = Acknowledgments(components: [
            Acknowledgment(
                name: "Widget", version: "2.0.0", license: "MIT",
                source: URL(string: "https://github.com/acme/widget"),
                about: """
                    Copyright (c) 2025 Acme. MIT License.
                    Draws the widgets. A Swift package dependency, pinned
                    exactly in Packages/PracticeKit/Package.swift.
                    """,
                licenseTexts: [Acknowledgment.mitLicense]),
            Acknowledgment(
                name: "Big Model", version: nil, license: "MIT",
                source: URL(string: "https://huggingface.co/acme/big-model"),
                about: "Downloaded once, with your permission.", licenseTexts: []),
        ])
    }

    extension Acknowledgment {
        fileprivate static let longLicense = Acknowledgment(
            name: "A Component With A Long Name And Several Licenses", version: "12.3.45",
            license: "MIT AND BSD-2-Clause",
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
