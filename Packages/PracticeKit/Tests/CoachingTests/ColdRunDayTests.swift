import Coaching
import Foundation
import Journal
import Testing

/// Which day a song's cold run can be of those that pass it, and what the
/// coach says of it.
struct ColdRunDayTests {
    private static let day: TimeInterval = 86_400
    /// Dec 7, 2026, the day the song first held full speed, at midnight UTC.
    private static let heldDay = Date(timeIntervalSince1970: 1_796_601_600)
    private static let held = [DayTempo(day: heldDay, bpm: 92)]
    private static let dates = Date.FormatStyle(
        locale: Locale(identifier: "en_US"), timeZone: .gmt
    ).month().day()

    /// A cold run `days` after the song first held full speed, alone at
    /// full speed, clean or not.
    private static func coldRun(daysAfter days: Double, clean: Bool) -> ColdRunPoint {
        ColdRunPoint(
            day: heldDay + days * day, bpm: 92, isClean: clean, guitar: .silent)
    }

    private static func today(after coldRuns: [ColdRunPoint]) -> ColdRunDay? {
        ColdRunDay(held: held, coldRuns: coldRuns, fullSpeedBPM: 92, needed: 2)
    }

    @Test func theFirstColdRunSaysWhyItCountsAndWhatsLeft() throws {
        // Act
        let today = try #require(Self.today(after: []))

        // Assert
        #expect(today.number == 1)
        #expect(
            today.why(playing: "Harbor Road", cleanToPass: 5)
                == "You've played Harbor Road 5 clean in a row at full speed, so the cold run "
                + "is the test: clean at full speed, in the song's own key, with its guitar off, "
                + "on 2 different days means you can play it.")
        #expect(
            today.said(playing: "Harbor Road", dates: Self.dates)
                == "Day 1 of 2: clean today and on another day, and you can play Harbor Road.")
    }

    @Test func dayTwoNamesDayOnesDateAndSkipsWhy() throws {
        // Act: Dec 9's cold run clean
        let today = try #require(Self.today(after: [Self.coldRun(daysAfter: 2, clean: true)]))

        // Assert
        #expect(today.why(playing: "Harbor Road", cleanToPass: 5) == nil)
        #expect(
            today.said(playing: "Harbor Road", dates: Self.dates)
                == "Day 2 of 2: clean today and you can play Harbor Road. Day 1 was Dec 9.")
    }

    @Test func aDayOneAgainAfterAMissSkipsWhy() throws {
        // Act: Dec 9's clean, Dec 10's missed
        let today = try #require(
            Self.today(after: [
                Self.coldRun(daysAfter: 2, clean: true), Self.coldRun(daysAfter: 3, clean: false),
            ]))

        // Assert: day 1 again, why said before the first only
        #expect(today.number == 1)
        #expect(today.why(playing: "Harbor Road", cleanToPass: 5) == nil)
        #expect(
            today.said(playing: "Harbor Road", dates: Self.dates)
                == "Day 1 of 2: clean today and on another day, and you can play Harbor Road.")
    }

    @Test func aColdRunOnTheDayFullSpeedWasHeldIsntTheFirst() throws {
        // Act: a cold run that day came before the reps that held it
        let today = try #require(Self.today(after: [Self.coldRun(daysAfter: 0, clean: false)]))

        // Assert
        #expect(today.why(playing: "Harbor Road", cleanToPass: 5) != nil)
    }

    @Test func aSongPassedOrNotYetAtFullSpeedHasNoColdRunDay() {
        // Act
        let passed = Self.today(after: [
            Self.coldRun(daysAfter: 1, clean: true), Self.coldRun(daysAfter: 2, clean: true),
        ])
        let slower = ColdRunDay(
            held: [DayTempo(day: Self.heldDay, bpm: 80)], coldRuns: [], fullSpeedBPM: 92,
            needed: 2)

        // Assert
        #expect(passed == nil)
        #expect(slower == nil)
    }
}
