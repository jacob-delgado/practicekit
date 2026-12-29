import PracticeVocabulary
import Testing

struct RigEditTests {
    @Test func anEditHoldsOnlyTheSettingsChanged() {
        // Arrange
        let kept = Rig.starters[0]
        var turned = kept
        turned.drive.isOn = true
        turned.drive.drive = 8

        // Act
        var edit = RigEdit(of: kept)
        edit.record(turned)

        // Assert
        #expect(edit.settings == [.driveIsOn, .drive])
    }

    @Test func twoWindowsEditsOfOneRigAreBothKept() {
        // Arrange: one window turns the drive up, the other the echo on,
        // each from the rig as it was
        let kept = Rig.starters[0]
        var driven = kept
        driven.drive.drive = 9
        var echoed = kept
        echoed.echo.isOn = true
        var first = RigEdit(of: kept)
        first.record(driven)
        var second = RigEdit(of: kept)
        second.record(echoed)

        // Act
        let both = second.applied(to: first.applied(to: kept))

        // Assert
        #expect(both.drive.drive == 9)
        #expect(both.echo.isOn)
    }

    @Test func aSettingTurnedBackStaysInTheEdit() {
        // Arrange: the gain up, then back where it was
        let kept = Rig.starters[1]
        var up = kept
        up.amp.gain += 2
        var edit = RigEdit(of: kept)
        edit.record(up)

        // Act
        edit.record(kept)

        // Assert: written back, over another window's change meanwhile
        #expect(edit.settings == [.ampGain])
        #expect(edit.rig == kept)
    }

    @Test(arguments: Rig.Setting.allCases)
    func eachSettingIsTakenAlone(_ setting: Rig.Setting) {
        // Arrange: a rig with every setting changed from the starter's
        let kept = Rig.starters[2]
        let changed = Self.everySettingChanged(from: kept)

        // Act
        let taken = kept.taking([setting], from: changed)

        // Assert: that setting differs, and no other
        #expect(taken.settings(differingFrom: kept) == [setting])
    }

    @Test func theCabinetIsASetting() {
        // Arrange
        let kept = Rig.starters[0]
        var other = kept
        other.cabinet = .direct

        // Act
        let differing = other.settings(differingFrom: kept)

        // Assert
        #expect(differing == [.cabinet])
    }

    private static func everySettingChanged(from rig: Rig) -> Rig {
        var changed = rig
        changed.name += " changed"
        changed.gate.isOn.toggle()
        changed.drive.isOn.toggle()
        changed.echo.isOn.toggle()
        changed.room.isOn.toggle()
        for knob in [
            \Rig.gate.threshold, \.drive.drive, \.drive.tone, \.drive.level, \.amp.gain, \.amp.bass,
            \.amp.middle, \.amp.treble, \.echo.time, \.echo.feedback, \.echo.mix, \.room.size,
            \.room.mix, \.guitarVolume,
        ] {
            changed[keyPath: knob] += 1
        }
        changed.cabinet = rig.cabinet == .direct ? .open1x12 : .direct
        return changed
    }
}
