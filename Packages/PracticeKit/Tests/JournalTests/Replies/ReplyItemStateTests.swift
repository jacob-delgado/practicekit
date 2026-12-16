import Foundation
import Journal
import Testing

/// One comment's or suggestion's state in a person's journal, as replies
/// sent at different times come in, in any order: only a reply sent later
/// than the last one heard changes it, and a suggestion the person
/// answered stays answered.
struct ReplyItemStateTests {
    typealias State = ReplyItemState<String>
    typealias Item = ReplyItem<String>

    /// When the reply heard last was sent.
    static let heard = Date(timeIntervalSince1970: 1_797_000_000)

    /// A reply sent before the one heard last, at the same moment, or
    /// after it.
    enum Sent: CaseIterable, Sendable {
        case earlier, same, later

        var date: Date {
            switch self {
            case .earlier: ReplyItemStateTests.heard.addingTimeInterval(-60)
            case .same: ReplyItemStateTests.heard
            case .later: ReplyItemStateTests.heard.addingTimeInterval(60)
            }
        }
    }

    struct Case: Sendable, CustomTestStringConvertible {
        let state: State
        let sent: Sent
        let expected: State
        let name: String

        var testDescription: String { "\(name), sent \(sent)" }
    }

    static let comment = Item.comment(text: "Nice tone")
    static let edited = Item.comment(text: "Nice tone, steady time")
    static let pending = Item.suggestion("Play it at 80", answer: .pending)
    static let accepted = Item.suggestion("Play it at 80", answer: .accepted)
    static let declined = Item.suggestion("Play it at 80", answer: .declined)
    static let otherPending = Item.suggestion("Play it at 90", answer: .pending)

    /// Each state, an item arriving that a reply sent `sent` holds.
    static func receiving(
        _ item: Item, in name: String, _ state: State, expect: [Sent: State]
    )
        -> [Case]
    {
        Sent.allCases.map { sent in
            Case(state: state, sent: sent, expected: expect[sent] ?? state, name: name)
        }
    }

    static let receivedCases: [(Item, [Case])] = [
        (
            comment,
            receiving(
                comment, in: "nothing heard", .absent,
                expect: [
                    .earlier: .held(sentAt: Sent.earlier.date, comment),
                    .same: .held(sentAt: Sent.same.date, comment),
                    .later: .held(sentAt: Sent.later.date, comment),
                ])
        ),
        (
            edited,
            receiving(
                edited, in: "a comment, edited", .held(sentAt: heard, comment),
                expect: [.later: .held(sentAt: Sent.later.date, edited)])
        ),
        (
            pending,
            receiving(
                pending, in: "answered, sent again alike", .held(sentAt: heard, accepted),
                expect: [.later: .held(sentAt: Sent.later.date, accepted)])
        ),
        (
            accepted,
            receiving(
                accepted, in: "pending, an answered copy", .held(sentAt: heard, pending),
                expect: [.later: .held(sentAt: Sent.later.date, accepted)])
        ),
        (
            otherPending,
            receiving(
                otherPending, in: "declined, then suggesting another",
                .held(sentAt: heard, declined),
                expect: [.later: .held(sentAt: Sent.later.date, otherPending)])
        ),
        (
            comment,
            receiving(
                comment, in: "taken back", .takenBack(sentAt: heard),
                expect: [.later: .held(sentAt: Sent.later.date, comment)])
        ),
    ]

    static let takenBackCases: [Case] =
        [
            Case(
                state: .absent, sent: .earlier, expected: .takenBack(sentAt: Sent.earlier.date),
                name: "nothing heard"),
            Case(
                state: .absent, sent: .later, expected: .takenBack(sentAt: Sent.later.date),
                name: "nothing heard"),
        ]
        + [comment, pending].flatMap { item in
            Sent.allCases.map { sent in
                Case(
                    state: .held(sentAt: heard, item), sent: sent,
                    expected: sent == .later
                        ? .takenBack(sentAt: Sent.later.date) : .held(sentAt: heard, item),
                    name: "held \(item)")
            }
        }
        + [accepted, declined].flatMap { item in
            Sent.allCases.map { sent in
                Case(
                    state: .held(sentAt: heard, item), sent: sent,
                    expected: .held(sentAt: sent == .later ? Sent.later.date : heard, item),
                    name: "answered \(item)")
            }
        }
        + Sent.allCases.map { sent in
            Case(
                state: .takenBack(sentAt: heard), sent: sent,
                expected: .takenBack(sentAt: sent == .later ? Sent.later.date : heard),
                name: "taken back")
        }

    @Test(arguments: receivedCases.flatMap { item, cases in cases.map { (item, $0) } })
    func anItemReceived(item: Item, case example: Case) {
        // Act
        let next = example.state.receiving(item, sentAt: example.sent.date)

        // Assert
        #expect(next == example.expected)
    }

    @Test(arguments: takenBackCases)
    func anItemTakenBack(case example: Case) {
        // Act
        let next = example.state.takingBack(sentAt: example.sent.date)

        // Assert
        #expect(next == example.expected)
    }
}
