import Foundation
import Pipeline
import Testing

/// How much of the model's download is still to come, which the space a
/// window's imports need counts: all of it until it begins, the rest
/// while it runs or is paused, none once it is in or can't come.
@MainActor
struct SeparationModelDownloadLeftTests {
    private nonisolated static let folder = URL(
        filePath: "/Models/model", directoryHint: .isDirectory)

    @Test(arguments: [
        (SeparationModel.State.missing, 1.0),
        (.downloadFailed, 1.0),
        (.downloading(0.25), 0.75),
        (.paused(0.5), 0.5),
        (.checking, 0.0),
        (.ready(folder), 0.0),
        (.verifying(folder), 0.0),
        (.wontStart(folder), 0.0),
        (.noFolder, 0.0),
    ])
    func whatIsStillToComeFollowsTheModelsState(state: SeparationModel.State, left: Double) {
        // Arrange
        let model = SeparationModel(showing: state)

        // Act
        let stillToCome = model.downloadStillToCome

        // Assert
        #expect(stillToCome == Int64(Double(model.downloadBytes) * left))
    }
}
