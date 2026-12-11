import Foundation
import Journal
import Testing

/// A day on the tempo chart, said number by number for its hover and its
/// listed values.
struct TempoDayTests {
    private static let day = Date(timeIntervalSince1970: 1_796_342_400)

    @Test func everyNumberIsNamed() {
        // Arrange: held at 92, once clean at 96, a clean cold run at 80
        // with the guitar off
        let coldRun = ColdRunPoint(day: Self.day, bpm: 80, isClean: true, guitar: .silent)
        let tempoDay = TempoDay(
            inARow: 5, heldBPM: 92, fastestBPM: 96, line: .wholeSong(coldRun: .played(coldRun)))

        // Act
        let said = tempoDay.said

        // Assert
        #expect(
            said
                == "5 clean runs in a row at 92 BPM; fastest clean run at 96 BPM; cold run clean at 80 BPM, with the song's guitar off"
        )
    }

    @Test func aFastestRunNoFasterThanTheLineIsLeftUnsaidAndAMissingColdRunIsSaid() {
        // Arrange
        let tempoDay = TempoDay(
            inARow: 5, heldBPM: 120, fastestBPM: 120, line: .wholeSong(coldRun: .none))

        // Act
        let said = tempoDay.said

        // Assert
        #expect(said == "5 clean runs in a row at 120 BPM; no cold run")
    }

    @Test(arguments: [
        (
            TempoDay.ColdRunPlayed.played(
                ColdRunPoint(day: day, bpm: 70, isClean: false, guitar: .heard)),
            "Cold run not clean at 70 BPM"
        ),
        (.overPartOfTheSong, "Cold run played over part of the song"),
    ])
    func aDayOfAColdRunAloneSaysIt(coldRun: TempoDay.ColdRunPlayed, said: String) {
        // Arrange
        let tempoDay = TempoDay(
            inARow: 5, heldBPM: nil, fastestBPM: nil, line: .wholeSong(coldRun: coldRun))

        // Act & Assert
        #expect(tempoDay.said == said)
    }

    @Test func aSectionsDaySaysTheWholeSongsAndNoColdRun() {
        // Arrange
        let held = TempoDay(
            inARow: 5, heldBPM: 72, fastestBPM: 76, line: .section(wholeSongBPM: 64))
        let fastestAlone = TempoDay(
            inARow: 5, heldBPM: nil, fastestBPM: 70, line: .section(wholeSongBPM: nil))

        // Act & Assert: a cold run is the whole song's
        #expect(
            held.said
                == "5 clean runs in a row at 72 BPM; fastest clean run at 76 BPM; the whole song at 64 BPM"
        )
        #expect(fastestAlone.said == "Fastest clean run at 70 BPM")
    }
}
