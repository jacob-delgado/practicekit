import Pipeline
import SwiftUI

/// Asks for, or shows the progress of, the one-time model download.
struct ModelStatusView: View {
    let model: ImportModel

    var body: some View {
        switch model.separation.state {
        case .downloading(let fraction):
            GroupBox {
                HStack(spacing: 12) {
                    ProgressView(value: fraction) {
                        Text("Downloading the instrument separator")
                    } currentValueLabel: {
                        // Each second, as well as as bytes come: a download
                        // nothing comes to says so without a byte to say it.
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            // Primary: secondary, it read as a note, not the
                            // download's progress.
                            Text(
                                came(
                                    fraction,
                                    estimate: model.separation.downloadEstimate(at: .now))
                            )
                            .foregroundStyle(.primary)
                        }
                    }
                    Button("Pause Download") { model.separation.pauseDownload() }
                }
            }
        case .paused(let fraction):
            // As it was while it downloaded, so the box doesn't jump: what
            // came is kept, and Resume carries on from there.
            GroupBox {
                HStack(spacing: 12) {
                    ProgressView(value: fraction) {
                        Text("Download paused")
                    } currentValueLabel: {
                        Text(came(fraction)).foregroundStyle(.primary)
                    }
                    Button("Resume Download") { model.downloadModel() }
                }
            }
        // The sentence takes the width the button leaves. Fixed to its
        // own height beside a Spacer, it was laid out a word wide and a
        // window tall, which put the button out of reach.
        case .missing where model.isBusy:
            GroupBox {
                HStack {
                    Text(
                        "Songs wait here until PracticeKit downloads its instrument separator (\(model.separation.downloadSize), once)."
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Download Separator") { model.downloadModel() }
                }
            }
        case .downloadFailed where model.isBusy:
            GroupBox {
                HStack {
                    TintedIconLabel.problem(
                        "The instrument separator couldn't be downloaded. Check your internet connection, then try again."
                    )
                    .acrossTheRow()
                    Button("Try Again") { model.downloadModel() }
                }
            }
        case .wontStart where model.isBusy:
            GroupBox {
                HStack {
                    TintedIconLabel.problem(SeparationModel.wontStartSentence)
                        .acrossTheRow()
                    Button("Try Again") { model.separation.tryAgain() }
                }
            }
        case .noFolder where model.isBusy:
            GroupBox {
                TintedIconLabel.problem(
                    "PracticeKit can't open the Application Support folder in your Library, so it has nowhere to keep the instrument separator. Check that folder in Finder, then quit and open PracticeKit again."
                )
                .acrossTheRow()
            }
        default:
            EmptyView()
        }
    }

    /// How much of the model has come, `fraction` of it, in sizes as
    /// Finder and Safari show a download (a percentage beside a size mixed
    /// two measures), and once the pace is steady about how long is left:
    /// "283 MB of 672.8 MB, about 3 minutes left"; while nothing comes,
    /// "283 MB of 672.8 MB, waiting for the connection…".
    private func came(_ fraction: Double, estimate: DownloadPace.Estimate? = nil) -> String {
        let total = model.separation.downloadBytes
        let come = Int64((fraction * Double(total)).rounded())
        let amount =
            "\(come.formatted(.byteCount(style: .file))) of \(total.formatted(.byteCount(style: .file)))"
        return switch estimate {
        case .left(let timeLeft): "\(amount), \(Self.words(for: timeLeft))"
        case .waitingForConnection: "\(amount), waiting for the connection…"
        case nil: amount
        }
    }

    /// "about 3 minutes left", in whole minutes; under one, "less than a
    /// minute left".
    private static func words(for timeLeft: Duration) -> String {
        guard timeLeft >= .seconds(60) else { return "less than a minute left" }
        let minutes = Duration.seconds(60) * Int((timeLeft / .seconds(60)).rounded())
        return "about \(minutes.formatted(.units(allowed: [.minutes], width: .wide))) left"
    }
}

#Preview("Downloading") {
    ModelStatusView(
        model: .preview(
            [.init(file: "Harbor Road.m4a", status: .waiting)], separation: .downloading(0.42))
    )
    .padding()
    .frame(width: 600)
}

#Preview("Paused") {
    ModelStatusView(
        model: .preview(
            [.init(file: "Harbor Road.m4a", status: .waiting)], separation: .paused(0.42))
    )
    .padding()
    .frame(width: 600)
}

#Preview("Songs waiting for it") {
    ModelStatusView(
        model: .preview([.init(file: "Harbor Road.m4a", status: .waiting)], separation: .missing)
    )
    .padding()
    .frame(width: 600)
}

#Preview("Download failed") {
    ModelStatusView(
        model: .preview(
            [.init(file: "Harbor Road.m4a", status: .waiting)], separation: .downloadFailed)
    )
    .padding()
    .frame(width: 600)
}

#Preview("Couldn't start") {
    ModelStatusView(
        model: .preview(
            [.init(file: "Harbor Road.m4a", status: .waiting)],
            separation: .wontStart(PreviewLibrary.folder))
    )
    .padding()
    .frame(width: 600)
}
