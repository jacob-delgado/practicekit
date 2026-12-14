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
                        // Primary: secondary, it read as a note, not the
                        // download's progress.
                        Text(came(fraction))
                            .foregroundStyle(.primary)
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
    /// Finder and Safari show a download: a percentage beside a size
    /// mixed two measures.
    private func came(_ fraction: Double) -> String {
        let total = model.separation.downloadBytes
        let come = Int64((fraction * Double(total)).rounded())
        return
            "\(come.formatted(.byteCount(style: .file))) of \(total.formatted(.byteCount(style: .file)))"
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
