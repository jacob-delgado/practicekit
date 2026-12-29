import Library
import PracticeVocabulary
import SwiftUI

/// The song's sections as labeled bands above the waveform, each at its
/// place in the song. Click one to jump there; its menu loops, renames,
/// confirms or removes it. A suggested section is dashed and ends in "?"
/// until the person says it looks right.
struct SectionStrip: View {
    let model: PlayerModel
    @Binding var renaming: SongSection?

    var body: some View {
        GeometryReader { geometry in
            ForEach(model.sections.all) { section in
                band(section, width: geometry.size.width)
            }
        }
        .frame(height: 28)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    private func band(_ section: SongSection, width: CGFloat) -> some View {
        let duration = max(model.durationSeconds, 1)
        let x = width * section.start / duration
        let length = max(24, width * (section.end - section.start) / duration)
        let isPlaying = model.currentSection?.id == section.id
        return Button {
            model.jump(to: section)
        } label: {
            Text(Self.title(of: section, rigSlot: model.rigSlot(of: section)))
                .font(.callout.weight(isPlaying ? .semibold : .regular))
                .lineLimit(1)
                .padding(.horizontal, 6)
                .frame(width: length, height: 24, alignment: .leading)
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
        }
        .buttonStyle(.plain)
        .offset(x: x)
        // Its whole name, which a narrow band cuts off, and what a click
        // does; the times alone said neither.
        .help(
            "\(Self.title(of: section, rigSlot: model.rigSlot(of: section))), \(WaveformView.clock(section.start)) to \(WaveformView.clock(section.end)): click to play from here"
        )
        .accessibilityLabel(
            "\(section.name)\(section.isConfirmed ? "" : ", suggested"), "
                + "\(WaveformView.clock(section.start)) to \(WaveformView.clock(section.end))"
                + (model.rigSlot(of: section).map { ", rig \($0.name)" } ?? "")
        )
        .contextMenu {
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
}

extension SectionStrip {
    /// "Verse", "Chorus?" while suggested, and the rig in `rigSlot` when
    /// it plays one: "Solo · Rig B".
    static func title(of section: SongSection, rigSlot: RigSlot?) -> String {
        (section.isConfirmed ? section.name : section.name + "?")
            + (rigSlot.map { " · Rig \($0.name)" } ?? "")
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
