import AVFoundation
import AppKit
import Journal
import Reports
import SwiftUI

/// A report opened for review (docs/design.md, *Reports*): the person's
/// sessions, a comment on any of them, goals to suggest and progress
/// marks, then Send Reply…. Nothing here changes the reviewer's own
/// journal.
struct ReviewView: View {
    let url: URL
    @State private var report: PracticeReport?
    @State private var reply: PracticeReport?
    @State private var comments: [UUID: String] = [:]
    @State private var goalText = ""
    @State private var goalDay = Date.now
    @State private var marks: [String: String] = [:]
    @AppStorage("reviewerName") private var reviewer = ""
    @State private var player: AVAudioPlayer?
    @State private var playing: UUID?

    var body: some View {
        Group {
            if let report {
                content(report)
            } else {
                ContentUnavailableView(
                    "Can't Read This Report", systemImage: "doc.questionmark",
                    description: Text("It may have been made by a newer PracticeKit."))
            }
        }
        .frame(minWidth: 620, minHeight: 520)
        .task {
            report = try? PracticeReport.read(from: url)
            reply = report.map { $0.reply(by: reviewer) }
        }
    }

    private func content(_ report: PracticeReport) -> some View {
        Form {
            header(report)
            sessions(report)
            if !report.recordings.isEmpty { recordings(report) }
            suggestGoal
            marks(report)
            sendSection(report)
        }
        .formStyle(.grouped)
        .navigationTitle("Review: \(report.personName)")
    }

    /// The person's takes, each to play; heard here, never imported.
    private func recordings(_ report: PracticeReport) -> some View {
        Section("Recordings") {
            ForEach(report.recordings) { recording in
                HStack {
                    Text(
                        "\(recording.song), \(recording.recordedAt.formatted(date: .abbreviated, time: .shortened))"
                            + (recording.speed == 1
                                ? "" : " at \(Int((recording.speed * 100).rounded()))%"))
                    Spacer()
                    Button(
                        playing == recording.id ? "Stop" : "Play",
                        systemImage: playing == recording.id ? "stop.fill" : "play.fill"
                    ) {
                        toggle(recording)
                    }
                    .accessibilityLabel(
                        "\(playing == recording.id ? "Stop" : "Play") \(recording.song) take")
                }
            }
        }
    }

    private func toggle(_ recording: PracticeReport.Recording) {
        if playing == recording.id {
            player?.stop()
            playing = nil
            return
        }
        player = try? AVAudioPlayer(contentsOf: PracticeReport.file(of: recording, in: url))
        player?.play()
        playing = player == nil ? nil : recording.id
    }

    private func header(_ report: PracticeReport) -> some View {
        Section {
            Text("\(report.personName)'s practice").font(
                .system(.title, design: .serif, weight: .bold))
            Text(
                "\(report.from.formatted(date: .abbreviated, time: .omitted)) to \(report.to.formatted(date: .abbreviated, time: .omitted)), \(report.sessions.count) sessions, \(report.lessons.count) lessons"
            )
            .foregroundStyle(.secondary)
            TextField(
                "Your name", text: $reviewer,
                prompt: Text("Your name, as it appears in the reply"))
        }
    }

    private func sessions(_ report: PracticeReport) -> some View {
        Section("Sessions") {
            if report.sessions.isEmpty {
                Text("No sessions in these days.").foregroundStyle(.secondary)
            }
            ForEach(report.sessions) { session in
                VStack(alignment: .leading, spacing: 6) {
                    Text(heading(session)).fontWeight(.medium)
                    if !session.note.isEmpty {
                        Text("“\(session.note)”").foregroundStyle(.secondary)
                    }
                    TextField(
                        "Comment", text: binding(session.id),
                        prompt: Text("A comment on this session"),
                        axis: .vertical)
                }
            }
        }
    }

    private var suggestGoal: some View {
        Section("Suggest a goal") {
            DatePicker("For", selection: $goalDay, displayedComponents: .date)
            HStack {
                TextField("Goal", text: $goalText, prompt: Text("Verse at 90 BPM"))
                Button("Add") {
                    reply?.suggestedGoals.append(.init(day: goalDay, text: goalText))
                    goalText = ""
                }
                .disabled(goalText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ForEach(reply?.suggestedGoals ?? []) { goal in
                Text("\(goal.day.formatted(date: .abbreviated, time: .omitted)): \(goal.text)")
            }
        }
    }

    @ViewBuilder
    private func marks(_ report: PracticeReport) -> some View {
        if !report.songs.isEmpty {
            Section("Progress marks") {
                ForEach(report.songs) { song in
                    Picker(song.song, selection: mark(song)) {
                        ForEach(SongProgress.Status.allCases, id: \.self) { status in
                            Text(SongStatusModel.title(status)).tag(status.rawValue)
                        }
                    }
                    .pickerStyle(.radioGroup)
                }
            }
        }
    }

    private func sendSection(_ report: PracticeReport) -> some View {
        Section {
            HStack {
                Spacer()
                Button("Send Reply…") { send(report) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(reviewer.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func heading(_ session: PracticeReport.Session) -> String {
        let reps = session.steps.reduce((0, 0)) { ($0.0 + $1.clean, $0.1 + $1.missed) }
        return
            "\(session.startedAt.formatted(.dateTime.weekday(.wide).month().day())): \(session.practicedMinutes) of \(session.plannedMinutes) min\(session.song.map { ", \($0)" } ?? ""), \(reps.0) clean, \(reps.1) missed"
    }

    private func binding(_ id: UUID) -> Binding<String> {
        Binding {
            comments[id] ?? ""
        } set: {
            comments[id] = $0
        }
    }

    private func mark(_ song: PracticeReport.SongStatus) -> Binding<String> {
        Binding {
            marks[song.song] ?? song.status
        } set: {
            marks[song.song] = $0
        }
    }

    private func send(_ report: PracticeReport) {
        guard var reply else { return }
        reply.reviewer = reviewer
        reply.comments = comments.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { .init(sessionID: $0.key, day: nil, text: $0.value) }
        reply.marks = report.songs.compactMap { song in
            guard let status = marks[song.song], status != song.status else { return nil }
            return .init(song: song.song, status: status)
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Reply to \(report.personName).\(PracticeReport.fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? reply.write(to: url)
    }
}
