import AppKit
import AudioEngine
import Library
import PracticeVocabulary
import SwiftUI

/// The song's sections as labeled bands above the waveform, each at its
/// place in the song. Click one to play it from its start; its menu
/// loops, renames, confirms or removes it. A suggested section is dashed
/// and ends in "?" until the person says it looks right. A section lying
/// inside another, or across where two meet, sits whole on a row beneath
/// it (``SongSections/rows()``): where sections lie decides the rows, never
/// how wide the strip is, so a song with nothing marked inside another
/// has one row at every width.
struct SectionStrip: View {
    let model: PlayerModel
    @Binding var renaming: SongSection?

    /// A row's height: a band, and the gap under it.
    static let rowHeight: CGFloat = 28

    var body: some View {
        let sections = model.sections
        let rows = sections.rows()
        GeometryReader { geometry in
            let placed = SectionBands.placing(
                rows, width: geometry.size.width, duration: model.durationSeconds,
                title: { Self.bandTitle(of: $0, rigSlot: model.rigSlot(of: $0)) },
                measure: SectionBand.width(of:))
            ForEach(Array(sections.all.enumerated()), id: \.element.id) { index, section in
                if let place = placed[section.id] {
                    band(section, setting: sections.setting(of: section), at: place)
                        // Read in song order across the rows, as Next and
                        // Previous Section step: drawn on rows, they'd be
                        // read by place, the top row first.
                        .accessibilitySortPriority(Double(sections.all.count - index))
                }
            }
        }
        .frame(height: CGFloat(max(rows.count, 1)) * Self.rowHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    private func band(
        _ section: SongSection, setting: SongSections.Setting?, at place: BandPlace
    ) -> some View {
        let isPlaying = model.currentSection?.id == section.id
        let title = Self.title(of: section, rigSlot: model.rigSlot(of: section))
        return Button {
            model.jump(to: section)
        } label: {
            SectionBand(
                section: section, place: place, isPlaying: isPlaying,
                rigSlot: model.rigSlot(of: section))
        }
        .buttonStyle(.plain)
        .offset(x: place.drawnX, y: CGFloat(place.row) * Self.rowHeight)
        .help(Self.help(for: section, titled: title, setting: setting))
        .accessibilityLabel(
            Self.label(for: section, setting: setting, rigSlot: model.rigSlot(of: section))
        )
        .accessibilityAddTraits(isPlaying ? .isSelected : [])
        .contextMenu { menu(section) }
    }

    /// A band's Control-click menu.
    @ViewBuilder
    private func menu(_ section: SongSection) -> some View {
        Button("Loop \(section.name)") { model.loop(section) }
        if !section.isConfirmed {
            Button("Looks Right") { model.confirm(section) }
        }
        Button("Rename…") { renaming = section }
        Picker("Rig", selection: rigBinding(section)) {
            Text("Keep the Rig That's On").tag(RigSlot?.none)
            ForEach(RigSlot.allCases, id: \.self) { slot in
                Text("Rig \(slot.name)").tag(RigSlot?.some(slot))
            }
        }
        Divider()
        Button("Remove Section", role: .destructive) { model.remove(section) }
    }
}

/// A section's band, with its name inside it or in a flag beside it that
/// the band runs on into, one shape: a name on bare strip beside an empty
/// box read as a checkbox. Its outline, in the label color, dashed while
/// suggested, is what shows it in any accent color; the accent fills it,
/// strongest for the section playing, which is outlined thicker and named
/// in semibold too, so the band playing shows by its shape, not its hue
/// alone.
struct SectionBand: View {
    let section: SongSection
    let place: BandPlace
    let isPlaying: Bool
    /// The rig it plays, if any, whose letter a short band keeps whole:
    /// the sound a player needs mid-song.
    let rigSlot: RigSlot?

    var body: some View {
        HStack(spacing: 0) {
            if case .before(_, let width) = place.name { flag(width: width) }
            inside
                .frame(width: place.length, height: 24, alignment: .leading)
                .background(.tint.opacity(isPlaying ? 0.35 : 0.15))
                .overlay(alignment: joinEdge) { join }
            if case .after(_, let width) = place.name { flag(width: width) }
        }
        .font(.callout.weight(isPlaying ? .semibold : .regular))
        .lineLimit(1)
        .clipShape(.rect(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(outlineColor, style: outlineStyle)
        }
        .contentShape(.rect)
    }

    /// The outline's color: the label color, at full strength for the
    /// band playing.
    private var outlineColor: Color {
        Color.primary.opacity(isPlaying ? 1 : Self.outlineOpacity)
    }

    /// The outline's line: thicker for the band playing, dashed while
    /// suggested.
    private var outlineStyle: StrokeStyle {
        StrokeStyle(lineWidth: isPlaying ? 2 : 1, dash: section.isConfirmed ? [] : [4, 3])
    }

    /// Where the band meets its flag: its end, before a name after it, or
    /// its start, after a name before it.
    private var joinEdge: Alignment {
        if case .before = place.name { .leading } else { .trailing }
    }

    /// A line in the outline's color and style where the band meets its
    /// flag, where the section really starts or ends: the fills' step
    /// there is the accent alone, about 1.1:1.
    @ViewBuilder private var join: some View {
        switch place.name {
        case .after, .before:
            JoinLine().stroke(outlineColor, style: outlineStyle).frame(width: 2, height: 24)
        case .inside, .letters: EmptyView()
        }
    }

    /// The label color's share in a band's outline, but the band playing's:
    /// measured in the previews' renders in the blue, yellow and graphite
    /// accents, at least 4.4:1 against the window and 3.9:1 against the
    /// band's fill in light, 5.8:1 and 4.2:1 in dark, past the 3:1 a mark
    /// needs.
    private static let outlineOpacity = 0.6

    /// The name inside the band, or its letters: none where it's beside
    /// it.
    @ViewBuilder private var inside: some View {
        switch place.name {
        case .inside: named.padding(.horizontal, SectionBands.namePadding)
        case .letters(let letters):
            // Clipped by the band, not cut to "…": a letter at least.
            Text(letters).fixedSize().padding(.horizontal, SectionBands.lettersPadding)
        case .after, .before: Color.clear
        }
    }

    /// The name beside the band, `width` wide, on a fainter fill than the
    /// band's own, so the band still shows how long its section lasts.
    private func flag(width: CGFloat) -> some View {
        named
            .padding(.horizontal, SectionBands.namePadding)
            .frame(width: width, height: 24, alignment: .leading)
            .background(.tint.opacity(0.05))
    }

    /// Its title, the name cut short before what follows it ("Ver…?",
    /// "So… · Rig B"): the rig is what a player needs mid-song, and the
    /// "?" says it's a suggestion however it's cut.
    @ViewBuilder private var named: some View {
        let title = SectionStrip.bandTitle(of: section, rigSlot: rigSlot)
        if title.kept.isEmpty {
            Text(title.name)
        } else {
            HStack(spacing: 0) {
                Text(title.name)
                Text(title.kept).layoutPriority(1)
            }
        }
    }

    /// How wide `text` is drawn in a band, at its widest, as the section
    /// playing. Measured with AppKit's font for the callout style the
    /// band sets, before layout: where the name goes decides what is
    /// drawn, and SwiftUI measures a text only once it's laid out.
    static func width(of text: String) -> CGFloat {
        let size = NSFont.preferredFont(forTextStyle: .callout).pointSize
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        return (text as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
    }
}

/// A line down the middle of its frame.
private struct JoinLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

extension SectionStrip {
    /// "Verse", "Chorus?" while suggested, and the rig in `rigSlot` when
    /// it plays one: "Solo · Rig B".
    static func title(of section: SongSection, rigSlot: RigSlot?) -> String {
        bandTitle(of: section, rigSlot: rigSlot).whole
    }

    /// What `section`'s band says: its name, then what a narrow band keeps
    /// whole, "?" while suggested and the rig in `rigSlot`, kept as "·B"
    /// in a band's letters.
    static func bandTitle(of section: SongSection, rigSlot: RigSlot?) -> BandTitle {
        BandTitle(
            name: section.name,
            kept: (section.isConfirmed ? "" : "?") + (rigSlot.map(rigSaid) ?? ""),
            keptInLetters: rigSlot.map { "·\($0.name)" } ?? "")
    }

    /// What a band adds for the rig it plays: " · Rig B".
    static func rigSaid(_ slot: RigSlot) -> String { " · Rig \(slot.name)" }

    /// Its whole name, which a narrow band cuts short, where it lies, its
    /// times and what a click does, `title` as the band shows it; a
    /// suggestion's says first that it's the app's guess, so two rows read
    /// as the app's guess and the person's own: "Hard bar, in Chorus?, 0:52
    /// to 0:56. Click to play from its start."
    static func help(
        for section: SongSection, titled title: String, setting: SongSections.Setting?
    ) -> String {
        let guess = section.isConfirmed ? "" : "PracticeKit's guess at this section: "
        let lies = setting.map {
            ", " + Self.lies($0, saying: "in") { $0.isConfirmed ? $0.name : $0.name + "?" }
        }
        return "\(guess)\(title)\(lies ?? ""), \(times(of: section)). Click to play from its start."
    }

    /// What VoiceOver reads: its name, whether it's suggested, in words,
    /// as the "?" and the dashes aren't heard, each with the section it
    /// describes, its times, where it lies and its rig: "Hard bar, 0:52 to
    /// 0:56, inside Chorus (suggested)".
    static func label(
        for section: SongSection, setting: SongSections.Setting?, rigSlot: RigSlot?
    )
        -> String
    {
        let said = { (section: SongSection) in
            section.isConfirmed ? section.name : "\(section.name) (suggested)"
        }
        return "\(said(section)), \(times(of: section))"
            + (setting.map { ", " + Self.lies($0, saying: "inside", naming: said) } ?? "")
            + (rigSlot.map { ", rig \($0.name)" } ?? "")
    }

    /// Where a section lies, `inside` the word for inside: "inside Solo's
    /// last bars in Solo", or "across Verse and Chorus", each section
    /// named by `name`.
    private static func lies(
        _ setting: SongSections.Setting, saying inside: String,
        naming name: (SongSection) -> String
    ) -> String {
        switch setting {
        case .inside(let around): "\(inside) " + around.map { name($0) }.joined(separator: " in ")
        case .across(let sections):
            "across " + sections.map { name($0) }.formatted(.list(type: .and, width: .standard))
        }
    }

    private static func times(of section: SongSection) -> String {
        "\(WaveformView.clock(section.start)) to \(WaveformView.clock(section.end))"
    }

    private func rigBinding(_ section: SongSection) -> Binding<RigSlot?> {
        Binding(get: { model.rigSlot(of: section) }, set: { model.setRig($0, for: section) })
    }
}

/// The section playing now and what can be done with it, on the player:
/// its Control-click menu's actions, which a beginner never found there.
/// With none playing, how to choose one.
struct SectionActions: View {
    let model: PlayerModel
    let section: SongSection?
    @Binding var renaming: SongSection?

    var body: some View {
        Group {
            if let section {
                FlowLayout(spacing: 10) {
                    Text(SectionStrip.title(of: section, rigSlot: model.rigSlot(of: section)))
                        .fontWeight(.semibold)
                    Button("Loop") { model.loop(section) }
                    if !section.isConfirmed {
                        Button("Looks Right") { model.confirm(section) }
                    }
                    Button("Rename…") { renaming = section }
                    rig(section)
                }
            } else {
                Text("Click a section above to play from it; what you can do with it shows here.")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Section")
    }

    /// Segments, not a pop-up, which fails the accessibility audit. Where
    /// the row is narrower than they and their label would like
    /// (``FlowLayout``), as beside a session's steps with the mixer open,
    /// the label goes above them and they narrow to the row: at their own
    /// width they ran past the player's edges.
    private func rig(_ section: SongSection) -> some View {
        BesideOrUnder(besideSpacing: 8, underSpacing: 4) {
            // The picker's hidden label names it for VoiceOver.
            Text("Rig").accessibilityHidden(true)
            Picker(
                "Rig",
                selection: Binding(
                    get: { model.rigSlot(of: section) }, set: { model.setRig($0, for: section) })
            ) {
                Text("Keep").tag(RigSlot?.none)
                ForEach(RigSlot.allCases, id: \.self) { slot in
                    Text(slot.name).tag(RigSlot?.some(slot))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .help(
                "The rig the Play window switches to for this section; Keep leaves the rig that's on"
            )
        }
    }
}

/// The actions of the section playing now (``SectionActions``), which
/// read it here: the player around them is never drawn again as the song
/// moves into another section.
struct SectionPlayingActions: View {
    let model: PlayerModel
    @Binding var renaming: SongSection?

    var body: some View {
        SectionActions(model: model, section: model.currentSection, renaming: $renaming)
    }
}

/// Asks for a name: a section's, to save the loop as one or rename one; a
/// setlist's; or a song's title.
struct NameSheet: View {
    let title: String
    let initial: String
    /// An example that reads as one, for the field while it's empty.
    var prompt = "Such as Verse or Chorus"
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).sheetTitleStyle()
            // An example that reads as one: a bare "Chorus" looked
            // already typed in.
            TextField("Name", text: $name, prompt: Text(prompt))
                .onSubmit(commit)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear { name = initial }
    }

    private func commit() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        save(trimmed)
        dismiss()
    }
}

#Preview("Sections, one suggested") {
    SectionStrip(model: .preview(), renaming: .constant(nil))
        .frame(width: 720)
        .padding()
}

#Preview("Many short sections") {
    let names = ["Intro", "Verse", "Pre-chorus build-up", "Chorus", "Instrumental break"]
    let starts = stride(from: 0.0, to: PlayerModel.previewSeconds, by: 12)
    let sections = starts.enumerated().map { index, start in
        SongSection(name: names[index % names.count], start: start, end: start + 12)
    }
    return SectionStrip(model: .preview(sections: sections), renaming: .constant(nil))
        .frame(width: 720)
        .padding()
}

#Preview("Parts inside and across others") {
    SectionStrip(
        model: .preview(sections: PlayerModel.previewNestedSections), renaming: .constant(nil)
    )
    .frame(width: 720)
    .padding()
}

// The smallest window's player: 760 less the sidebar as it opens (240)
// and the player's margins (48).
#Preview("Parts inside and across others, the smallest window") {
    SectionStrip(
        model: .preview(sections: PlayerModel.previewNestedSections), renaming: .constant(nil)
    )
    .frame(width: 472)
    .padding()
}

// A session's player, beside its steps: 321 points less its padding.
#Preview("Parts inside and across others, in a session") {
    SectionStrip(
        model: .preview(sections: PlayerModel.previewNestedSections), renaming: .constant(nil)
    )
    .frame(width: 273)
    .padding()
}

// The smallest window with the mixer open.
#Preview("Parts inside and across others, the mixer open") {
    SectionStrip(
        model: .preview(sections: PlayerModel.previewNestedSections), renaming: .constant(nil)
    )
    .frame(width: 190)
    .padding()
}

// Its solo on Rig B, in a session's player: a narrow band cuts the name
// and keeps the rig, "So·B", never "· Ri…".
#Preview("A solo on Rig B, in a session") {
    let model = PlayerModel.preview(sections: PlayerModel.previewNestedSections)
    for solo in model.sections.all where solo.name.hasPrefix("Solo") {
        model.setRig(.rigB, for: solo)
    }
    return SectionStrip(model: model, renaming: .constant(nil))
        .frame(width: 273)
        .padding()
}

#Preview("The form alone, in a session") {
    SectionStrip(model: .preview(), renaming: .constant(nil))
        .frame(width: 273)
        .padding()
}

// The accent colors as light as the window: the bands' outlines, in the
// label color, still show them, and the band playing.
#Preview("Parts inside others, yellow and graphite") {
    let model = PlayerModel.preview(sections: PlayerModel.previewNestedSections)
    return VStack(spacing: 16) {
        SectionStrip(model: model, renaming: .constant(nil)).tint(.yellow)
        SectionStrip(model: model, renaming: .constant(nil)).tint(.gray)
    }
    .frame(width: 472)
    .padding()
}

#Preview("A suggested section's actions") {
    let model = PlayerModel.preview()
    return SectionActions(
        model: model, section: model.sections.all.first { !$0.isConfirmed },
        renaming: .constant(nil)
    )
    .frame(width: 720)
    .padding()
}

#Preview("A section's actions in a session, the mixer open") {
    let model = PlayerModel.preview()
    // The player's width there, 321 points, less its padding.
    return SectionActions(
        model: model, section: model.sections.all.first { !$0.isConfirmed },
        renaming: .constant(nil)
    )
    .frame(width: 273)
    .padding()
}

#Preview("No section playing, narrow") {
    SectionActions(model: .preview(), section: nil, renaming: .constant(nil))
        .frame(width: 333)
        .padding()
}

#Preview("Save the loop as a section") {
    NameSheet(title: "Save Loop as Section", initial: "") { _ in }
}

#Preview("Rename a section") {
    NameSheet(title: "Rename Section", initial: "Chorus") { _ in }
}
