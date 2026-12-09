import SwiftUI
import Theory

extension FocusedValues {
    /// The window in front's Theory page, for View › Keys and Modes.
    @Entry var theory: LearnModel?
}

/// View › Keys and View › Modes: the Theory page's two views, as its
/// toolbar's switch chooses them (HIG: "The menu bar").
struct LearnCommands: Commands {
    @FocusedValue(\.theory) private var theory

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Picker(
                "Theory",
                selection: Binding(
                    get: { theory?.showing ?? .keys }, set: { theory?.show($0) })
            ) {
                ForEach(LearnModel.Showing.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .disabled(theory == nil)
            Divider()
        }
    }
}

extension TheoryLesson.Chapter {
    /// Its name, on the page's switch, in the View menu and over its
    /// lessons.
    var title: String {
        switch self {
        case .keys: "Keys"
        case .modes: "Modes"
        }
    }
}
