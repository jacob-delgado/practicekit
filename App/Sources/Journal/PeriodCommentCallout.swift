import SwiftUI

/// A reviewer's comment on a stretch of days, set apart above those days
/// as a callout: who and which days, then what they said. A line among
/// the days read as one of them.
struct PeriodCommentCallout: View {
    /// Who and which days: "Ms. Lee, Nov 27 – Dec 11".
    let heading: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "text.bubble")
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(heading):").fontWeight(.semibold)
                Text(text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}

#Preview("A comment on two weeks") {
    PeriodCommentCallout(
        heading: "Ms. Lee, Nov 27 – Dec 11",
        text: "Two steady weeks. Keep the chorus slow until it's clean five times."
    )
    .frame(width: 632)
    .padding()
}

#Preview("A long comment on one day") {
    PeriodCommentCallout(
        heading: "Ms. Lee, Dec 1",
        text:
            "The verse is nearly there: the change from G to C is clean now, but the strumming rushes into the chorus. Next week, play the last bar of the verse and the first of the chorus as a loop with the click at 70, and only speed up once it's clean five times in a row."
    )
    .frame(width: 632)
    .padding()
}

#Preview("A comment on two weeks, dark") {
    PeriodCommentCallout(
        heading: "Ms. Lee, Nov 27 – Dec 11",
        text: "Two steady weeks. Keep the chorus slow until it's clean five times."
    )
    .frame(width: 632)
    .padding()
    .preferredColorScheme(.dark)
}
