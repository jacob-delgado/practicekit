import Metronome
import Testing

struct ClickStateTests {
    /// The settings a lead-in begins with: 3/4, a bar counted in.
    private static let begun: MetronomeSettings = {
        var settings = MetronomeSettings()
        settings.setMeter(Meter(beats: 3, noteValue: 4))
        return settings
    }()

    @Test(arguments: [
        (ClickState.stopped, ClickState.leadingIn(by: begun, thenRunning: false)),
        (.running, .leadingIn(by: begun, thenRunning: true)),
        (
            .leadingIn(by: MetronomeSettings(), thenRunning: true),
            .leadingIn(by: begun, thenRunning: true)
        ),
        (
            .leadingIn(by: MetronomeSettings(), thenRunning: false),
            .leadingIn(by: begun, thenRunning: false)
        ),
    ])
    func aLeadInCarriesOnAsTheClickWas(was: ClickState, now: ClickState) {
        // Act
        let state = was.leadingIn(by: Self.begun)

        // Assert
        #expect(state == now)
    }

    @Test(arguments: [
        (ClickState.stopped, ClickState.running),
        (.running, .stopped),
        (.leadingIn(by: begun, thenRunning: false), .leadingIn(by: begun, thenRunning: true)),
        (.leadingIn(by: begun, thenRunning: true), .leadingIn(by: begun, thenRunning: false)),
    ])
    func startOrStopDuringALeadInChangesOnlyWhatFollowsIt(was: ClickState, now: ClickState) {
        // Act
        let state = was.toggled()

        // Assert
        #expect(state == now)
    }

    @Test(arguments: [
        (ClickState.leadingIn(by: begun, thenRunning: true), ClickState.running),
        (.leadingIn(by: begun, thenRunning: false), .stopped),
        (.running, .running),
        (.stopped, .stopped),
    ])
    func aLeadInEndsAsThePersonLeftTheClick(was: ClickState, now: ClickState) {
        // Act
        let state = was.leadInEnded()

        // Assert
        #expect(state == now)
    }

    @Test func theClickIsThePersonsToStopWhileItCountsIn() {
        // Act
        let running = [ClickState.running, .leadingIn(by: Self.begun, thenRunning: true)]
            .map(\.isRunning)
        let notRunning = [ClickState.stopped, .leadingIn(by: Self.begun, thenRunning: false)]
            .map(\.isRunning)

        // Assert
        #expect(running == [true, true])
        #expect(notRunning == [false, false])
    }

    /// A lead-in plays by the settings it began with, whatever they are
    /// now, so it lasts as long as what it counts in was promised.
    @Test func aLeadInPlaysItsCountInThenTheRhythmOrNothing() {
        // Arrange: the settings changed since, to 4/4 with no count-in
        var now = MetronomeSettings()
        now.countInBars = 0

        // Act
        let carryingOn = ClickState.leadingIn(by: Self.begun, thenRunning: true).playing(now)
        let alone = ClickState.leadingIn(by: Self.begun, thenRunning: false).playing(now)
        let running = ClickState.running.playing(now)

        // Assert
        #expect(carryingOn == Self.begun.leadingIn)
        #expect(alone == Self.begun.leadInAlone)
        #expect(running == now)
    }

    @Test(arguments: [
        (ClickState.stopped, MetronomeSettings?.none), (.running, nil),
        (.leadingIn(by: begun, thenRunning: false), begun),
        (.leadingIn(by: begun, thenRunning: true), begun),
    ])
    func aLeadInCountsByItsOwnSettingsWhetherOrNotTheClickCarriesOn(
        state: ClickState, countsBy settings: MetronomeSettings?
    ) {
        // Act & Assert
        #expect(state.isLeadingIn == (settings != nil))
        #expect(state.leadInSettings == settings)
    }
}
