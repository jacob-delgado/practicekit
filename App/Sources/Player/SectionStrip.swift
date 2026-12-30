import AppKit
import Library
import PracticeVocabulary
import SwiftUI

/// The song's sections as labeled bands above the waveform, each at its
/// place in the song. Click one to jump there; its menu loops, renames,
/// confirms or removes it. A suggested section is dashed and ends in "?"
/// until the person says it looks right. A section lying inside another,
/// or across where two meet, sits whole on a row beneath the one around
/// it (``SongSections/rows(eachAtLeast:)``): the strip takes a row more only while one
/// does, growing downward, so the song's form keeps the top row.
struct SectionStrip: View {
    let model: PlayerModel
    @Binding var renaming: SongSection?

    /// A row's height: a band, and the gap under it.
    static let rowHeight: CGFloat = 28
    /// The narrowest a band is drawn, however short its section.
    static let narrowestBand: CGFloat = 24

    /// The strip's width, as laid out, for its height: its rows depend on
    /// it, as a band too short for its name is drawn wider and may take a
    /// row of its own.
    @State private var width: CGFloat = 0

    var body: some View {
        let sections = model.sections
        GeometryReader { geometry in
            let placed = placing(
                rows(of: sections, width: geometry.size.width), geometry.size.width)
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
        .frame(height: CGFloat(max(rows(of: sections, width: width).count, 1)) * Self.rowHeight)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    /// `sections` in the rows the strip draws them on at `width`
    /// (``SongSections/rows(eachAtLeast:)``).
    private func rows(of sections: SongSections, width: CGFloat) -> [[SongSection]] {
        let duration = max(model.durationSeconds, 1)
        return sections.rows(
            eachAtLeast: width > 0 ? Double(Self.narrowestBand / width) * duration : 0)
    }

    /// Where a band is drawn: its row from the top, where it starts and
    /// how long it is, and the room it has on its row, up to the next
    /// band's start or the strip's end.
    private struct Place {
        let row: Int
        let x: CGFloat
        let length: CGFloat
        let room: CGFloat
    }

    /// Where each section of `rows` is drawn on a strip `width` wide, by
    /// its identity.
    private func placing(_ rows: [[SongSection]], _ width: CGFloat) -> [SongSection.ID: Place] {
        let duration = max(model.durationSeconds, 1)
        var placed: [SongSection.ID: Place] = [:]
        for (index, row) in rows.enumerated() {
            let starts = row.map { width * $0.start / duration }
            for (position, section) in row.enumerated() {
                let next = position + 1 < row.count ? starts[position + 1] : width
                let length = width * (section.end - section.start) / duration
                placed[section.id] = Place(
                    row: index, x: starts[position], length: max(Self.narrowestBand, length),
                    room: next - starts[position])
            }
        }
        return placed
    }

    private func band(
        _ section: SongSection, setting: SongSections.Setting?, at place: Place
    ) -> some View {
        let isPlaying = model.currentSection?.id == section.id
        let title = Self.title(of: section, rigSlot: model.rigSlot(of: section))
        let font = Font.callout.weight(isPlaying ? .semibold : .regular)
        // A band too short for its name has it beside, where its row has
        // room, so a part marked inside another is named, not "…".
        let beside = Self.titleWidth(title) + 12 > place.length ? place.room - place.length - 4 : 0
        let isNamedBeside = beside >= 32
        return Button {
            model.jump(to: section)
        } label: {
            HStack(spacing: 4) {
                Text(isNamedBeside ? "" : title)
                    .font(font)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .frame(width: place.length, height: 24, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.accentColor.opacity(isPlaying ? 0.35 : 0.15))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(
                                Color.accentColor,
                                style: StrokeStyle(
                                    lineWidth: 1, dash: section.isConfirmed ? [] : [4, 3])))
                if isNamedBeside {
                    Text(title).font(font).lineLimit(1)
                        .frame(maxWidth: beside, alignment: .leading)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: place.x, y: CGFloat(place.row) * Self.rowHeight)
        .help(Self.help(for: section, titled: title))
        .accessibilityLabel(
            Self.label(for: section, setting: setting, rigSlot: model.rigSlot(of: section))
        )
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

extension SectionStrip {
    /// "Verse", "Chorus?" while suggested, and the rig in `rigSlot` when
    /// it plays one: "Solo · Rig B".
    static func title(of section: SongSection, rigSlot: RigSlot?) -> String {
        (section.isConfirmed ? section.name : section.name + "?")
            + (rigSlot.map { " · Rig \($0.name)" } ?? "")
    }

    /// How wide `title` is drawn in a band, at its widest, as the section
    /// playing.
    private static func titleWidth(_ title: String) -> CGFloat {
        let size = NSFont.preferredFont(forTextStyle: .callout).pointSize
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        return (title as NSString).size(withAttributes: [.font: font]).width
    }

    /// Its whole name, which a narrow band cuts off, its times and what a
    /// click does, `title` as the band shows it; a suggestion's says first
    /// that it's the app's guess, so two rows read as the app's guess and
    /// the person's own.
    static func help(for section: SongSection, titled title: String) -> String {
        let times = "\(WaveformView.clock(section.start)) to \(WaveformView.clock(section.end))"
        let guess = section.isConfirmed ? "" : "PracticeKit's guess at this part: "
        return "\(guess)\(title), \(times): click to play from here"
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
