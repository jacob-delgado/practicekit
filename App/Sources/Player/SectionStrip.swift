import Library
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
            Text(Self.title(of: section))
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
        .help("\(WaveformView.clock(section.start)) to \(WaveformView.clock(section.end))")
        .accessibilityLabel(
            "\(section.name)\(section.isConfirmed ? "" : ", suggested"), "
                + "\(WaveformView.clock(section.start)) to \(WaveformView.clock(section.end))"
                + (section.rigSlot.map { ", rig \(PlayModel.slotNames[$0])" } ?? "")
        )
        .contextMenu {
            Button("Loop \(section.name)") { model.loop(section) }
            if !section.isConfirmed {
                Button("Looks Right") { model.confirm(section) }
            }
            Button("Rename…") { renaming = section }
            Picker("Rig", selection: rigBinding(section)) {
                Text("Whatever Is On").tag(Int?.none)
                ForEach(0..<4, id: \.self) { slot in
                    Text("Rig \(PlayModel.slotNames[slot])").tag(Int?.some(slot))
                }
            }
            Divider()
            Button("Remove Section", role: .destructive) { model.remove(section) }
        }
    }
}

extension SectionStrip {
    /// "Verse", "Chorus?" while suggested, and its rig's letter when it has
    /// one: "Verse (B)".
    static func title(of section: SongSection) -> String {
        (section.isConfirmed ? section.name : section.name + "?")
            + (section.rigSlot.map { " (\(PlayModel.slotNames[$0]))" } ?? "")
    }

    private func rigBinding(_ section: SongSection) -> Binding<Int?> {
        Binding(get: { section.rigSlot }, set: { model.setRig($0, for: section) })
    }
}

/// Asks for a section's name, to save the loop as a section or rename one.
struct SectionNameSheet: View {
    let title: String
    let initial: String
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.bold())
            TextField("Name", text: $name, prompt: Text("Chorus"))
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
    let model = PlayerModel.loaded(
        PreviewLibrary.songs[0], problems: LibraryProblems(),
        stemPeaks: PlayerModel.previewStemPeaks, durationSeconds: PlayerModel.previewSeconds,
        sections: sections)
    return SectionStrip(model: model, renaming: .constant(nil))
        .frame(width: 720)
        .padding()
}

#Preview("Save the loop as a section") {
    SectionNameSheet(title: "Save Loop as Section", initial: "") { _ in }
}

#Preview("Rename a section") {
    SectionNameSheet(title: "Rename Section", initial: "Chorus") { _ in }
}
