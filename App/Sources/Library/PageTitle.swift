import SwiftUI

extension Font {
    /// A screen's title, in New York, Apple's serif, as in the approved
    /// design: it marks where you are; everything else stays in the system
    /// font.
    static let pageTitle = Font.system(.largeTitle, design: .serif, weight: .bold)
}
