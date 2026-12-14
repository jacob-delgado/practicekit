import Foundation

/// What a value's JSON holds of it.
enum Encoded {
    /// The stored properties of `value` its JSON `json` leaves out, or
    /// holds nothing in, as paths ("sessions[].steps"): each property, and
    /// each of a list's records', left out by all of them. A property kept as
    /// `savedName` is written as `name`. One whose JSON isn't an object
    /// (a date, an identifier) is written whole, so isn't looked into.
    static func fieldsLeftOut(of value: Any, from json: Any, at path: String = "") -> [String] {
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional:
            guard let wrapped = mirror.children.first?.value else { return [path] }
            return fieldsLeftOut(of: wrapped, from: json, at: path)
        case .collection, .set:
            let elements = mirror.children.map(\.value)
            guard let written = json as? [Any], !elements.isEmpty, written.count == elements.count
            else { return [path] }
            let leftOutByEach = zip(elements, written).map { element, writtenElement in
                Set(fieldsLeftOut(of: element, from: writtenElement, at: path + "[]"))
            }
            return leftOutByEach.dropFirst().reduce(leftOutByEach[0]) { $0.intersection($1) }
                .sorted()
        case .dictionary:
            return mirror.children.isEmpty ? [path] : []
        case .struct, .class:
            guard let object = json as? [String: Any] else { return [] }
            return mirror.children.flatMap { child -> [String] in
                guard let label = child.label else { return [] }
                let key = writtenName(of: label)
                let childPath = path.isEmpty ? key : path + "." + key
                guard let written = object[key] else { return [childPath] }
                return fieldsLeftOut(of: child.value, from: written, at: childPath)
            }
        default:
            return []
        }
    }

    private static func writtenName(of label: String) -> String {
        guard let name = label.wholeMatch(of: /saved(?<first>[A-Z])(?<rest>.*)/) else {
            return label
        }
        return name.first.lowercased() + name.rest
    }
}
