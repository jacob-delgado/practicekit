import PracticeVocabulary
import Testing

struct SongClickSettingTests {
    @Test func aSongsClickStartsOffAndSilent() {
        // Act
        let setting = SongClickSetting()

        // Assert
        #expect(!setting.isOn)
        #expect(setting.volume == 0)
    }

    @Test(arguments: [(Float(0), false), (0.5, true), (1, true)])
    func aVolumeSavedReadsAsOnOrOff(volume: Float, isOn: Bool) {
        // Act
        let setting = SongClickSetting(volume: volume)

        // Assert
        #expect(setting.isOn == isOn)
        #expect(setting.volume == volume)
    }

    @Test func aClickTurnedOnPlaysAtItsLevel() {
        // Arrange
        var setting = SongClickSetting()

        // Act
        setting.turnOn()
        setting.level = 0.3

        // Assert
        #expect(setting.volume == 0.3)
    }

    @Test func aClickTurnedOffIsSilent() {
        // Arrange
        var setting = SongClickSetting(volume: 0.5)

        // Act
        setting.turnOff()

        // Assert
        #expect(setting.volume == 0)
    }

    @Test func aClickTurnedBackOnKeepsItsLevel() {
        // Arrange: set quieter, then off
        var setting = SongClickSetting(volume: 0.3)
        setting.turnOff()

        // Act
        setting.turnOn()

        // Assert: as loud as the person left it
        #expect(setting.volume == 0.3)
    }

    @Test(arguments: [(Float(0), Float(0.05)), (0.01, 0.05), (2, 1), (.nan, 0.8)])
    func aLevelSetIsKeptWithinItsLevels(set: Float, kept: Float) {
        // Arrange
        var setting = SongClickSetting(volume: 0.5)

        // Act
        setting.level = set

        // Assert
        #expect(setting.level == kept)
    }

    @Test(arguments: [(Float(0.01), Float(0.05)), (3, 1)])
    func aVolumeOutsideTheLevelsPlaysAtTheNearest(volume: Float, plays: Float) {
        // Act
        let setting = SongClickSetting(volume: volume)

        // Assert
        #expect(setting.volume == plays)
    }
}
