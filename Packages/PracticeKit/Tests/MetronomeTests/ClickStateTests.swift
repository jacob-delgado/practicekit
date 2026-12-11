import Metronome
import Testing

struct ClickStateTests {
    @Test(arguments: [
        (ClickState.stopped, ClickState.leadingIn(thenRunning: false)),
        (.running, .leadingIn(thenRunning: true)),
        (.leadingIn(thenRunning: true), .leadingIn(thenRunning: true)),
        (.leadingIn(thenRunning: false), .leadingIn(thenRunning: false)),
    ])
    func aLeadInCarriesOnAsTheClickWas(was: ClickState, now: ClickState) {
        // Act
        let state = was.leadingIn()

        // Assert
        #expect(state == now)
    }

    @Test(arguments: [
        (ClickState.stopped, ClickState.running),
        (.running, .stopped),
        (.leadingIn(thenRunning: false), .leadingIn(thenRunning: true)),
        (.leadingIn(thenRunning: true), .leadingIn(thenRunning: false)),
    ])
    func startOrStopDuringALeadInChangesOnlyWhatFollowsIt(was: ClickState, now: ClickState) {
        // Act
        let state = was.toggled()

        // Assert
        #expect(state == now)
    }

    @Test(arguments: [
        (ClickState.leadingIn(thenRunning: true), ClickState.running),
        (.leadingIn(thenRunning: false), .stopped),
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
        let running = [ClickState.running, .leadingIn(thenRunning: true)].map(\.isRunning)
        let notRunning = [ClickState.stopped, .leadingIn(thenRunning: false)].map(\.isRunning)

        // Assert
        #expect(running == [true, true])
        #expect(notRunning == [false, false])
    }

    @Test func aLeadInPlaysItsCountInThenTheRhythmOrNothing() {
        // Arrange
        var settings = MetronomeSettings()
        settings.countInBars = 0

        // Act
        let carryingOn = ClickState.leadingIn(thenRunning: true).playing(settings)
        let alone = ClickState.leadingIn(thenRunning: false).playing(settings)
        let running = ClickState.running.playing(settings)

        // Assert
        #expect(carryingOn == settings.leadingIn)
        #expect(alone == settings.leadInAlone)
        #expect(running == settings)
    }

    @Test(arguments: [
        (ClickState.stopped, false), (.running, false), (.leadingIn(thenRunning: false), true),
        (.leadingIn(thenRunning: true), true),
    ])
    func aLeadInCountsWhetherOrNotTheClickCarriesOn(state: ClickState, isLeadingIn: Bool) {
        // Act & Assert
        #expect(state.isLeadingIn == isLeadingIn)
    }
}
