import XCTest

/// An element as a test makes it, for what reads an element's snapshot:
/// its type, its words, its frame and what it holds. The app isn't
/// launched: an element read from it can't be made to order.
@MainActor
final class ElementSnapshotDouble: NSObject, XCUIElementSnapshot {
    let elementType: XCUIElement.ElementType
    let label: String
    let value: Any?
    let frame: CGRect
    let children: [any XCUIElementSnapshot]
    let identifier = ""
    let title = ""
    let placeholderValue: String? = nil
    let isEnabled = true
    let isSelected = false
    let hasFocus = false
    let horizontalSizeClass = XCUIElement.SizeClass.unspecified
    let verticalSizeClass = XCUIElement.SizeClass.unspecified
    var dictionaryRepresentation: [XCUIElement.AttributeName: Any] { [:] }

    init(
        _ elementType: XCUIElement.ElementType, label: String = "", value: Any? = nil,
        frame: CGRect = .zero, children: [any XCUIElementSnapshot] = []
    ) {
        self.elementType = elementType
        self.label = label
        self.value = value
        self.frame = frame
        self.children = children
    }
}
