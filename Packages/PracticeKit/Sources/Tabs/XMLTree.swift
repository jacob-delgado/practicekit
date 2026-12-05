import Foundation

/// A parsed XML element: just what the tab readers need. External entities
/// are never resolved.
final class TabXML {
    let name: String
    let attributes: [String: String]
    private(set) var children: [TabXML] = []
    fileprivate(set) var text = ""

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    /// The first child named `name`.
    func child(_ name: String) -> TabXML? {
        children.first { $0.name == name }
    }

    /// Every child named `name`.
    func children(_ name: String) -> [TabXML] {
        children.filter { $0.name == name }
    }

    /// The first element named `name` anywhere below.
    func descendant(_ name: String) -> TabXML? {
        for child in children {
            if child.name == name { return child }
            if let found = child.descendant(name) { return found }
        }
        return nil
    }

    /// Every element named `name` anywhere below, in document order.
    func descendants(_ name: String) -> [TabXML] {
        children.flatMap { ($0.name == name ? [$0] : []) + $0.descendants(name) }
    }

    /// The text inside, trimmed.
    var value: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The trimmed text of the child named `name`.
    func value(of name: String) -> String? { child(name)?.value }

    fileprivate func append(_ child: TabXML) { children.append(child) }

    /// The root element of `data`, or nil when it isn't well-formed XML.
    static func parse(_ data: Data) -> TabXML? {
        let builder = Builder()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = builder
        guard parser.parse() else { return nil }
        return builder.root
    }
}

private final class Builder: NSObject, XMLParserDelegate {
    var root: TabXML?
    private var stack: [TabXML] = []

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String] = [:]
    ) {
        let element = TabXML(name: name, attributes: attributes)
        stack.last?.append(element)
        if root == nil { root = element }
        stack.append(element)
    }

    func parser(
        _ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
        qualifiedName: String?
    ) {
        _ = stack.popLast()
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        stack.last?.text += String(bytes: block, encoding: .utf8) ?? ""
    }
}
