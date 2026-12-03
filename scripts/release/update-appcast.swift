// Adds a release to Sparkle's appcast (the feed the app checks for updates):
// the newest release first, a version released again replacing its earlier
// item, and the 20 newest kept. Creates the feed if it does not exist yet.
//
// Usage:
//   swift scripts/release/update-appcast.swift <appcast.xml> --version X.Y.Z \
//     --url <zip url> --signature <EdDSA, base64> --length <bytes> \
//     --minimum-system <macOS version> --notes-url <release page>
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("update-appcast: \(message)\n".utf8))
    exit(1)
}

/// The attribute or namespace node Foundation returns as Any.
func node(_ made: Any) -> XMLNode {
    guard let node = made as? XMLNode else { fail("could not make an XML node") }
    return node
}

let sparkle = "http://www.andymatuschak.org/xml-namespaces/sparkle"
let keptItems = 20

var arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else { fail("usage: see the top of update-appcast.swift") }
let path = arguments.removeFirst()
var options: [String: String] = [:]
while arguments.count >= 2, arguments[0].hasPrefix("--") {
    options[String(arguments[0].dropFirst(2))] = arguments[1]
    arguments.removeFirst(2)
}
func option(_ name: String) -> String {
    guard let value = options[name], !value.isEmpty else { fail("--\(name) is required") }
    return value
}
let version = option("version")
guard
    version.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$"#, options: .regularExpression)
        != nil
else { fail("'\(version)' is not a vX.Y.Z version without the v") }
guard Int(option("length")) != nil else { fail("--length must be a number of bytes") }

let document: XMLDocument
if FileManager.default.fileExists(atPath: path) {
    do {
        document = try XMLDocument(contentsOf: URL(filePath: path), options: [.nodePreserveAll])
    } catch {
        fail("cannot read \(path): \(error)")
    }
} else {
    let rss = XMLElement(name: "rss")
    rss.addAttribute(node(XMLNode.attribute(withName: "version", stringValue: "2.0")))
    rss.addNamespace(node(XMLNode.namespace(withName: "sparkle", stringValue: sparkle)))
    let channel = XMLElement(name: "channel")
    channel.addChild(XMLElement(name: "title", stringValue: "PracticeKit"))
    rss.addChild(channel)
    document = XMLDocument(rootElement: rss)
    document.characterEncoding = "utf-8"
    document.version = "1.0"
}
guard let channel = document.rootElement()?.elements(forName: "channel").first else {
    fail("\(path) has no channel")
}

// Drop an earlier item for this version.
for item in channel.elements(forName: "item")
where item.elements(forLocalName: "version", uri: sparkle).first?.stringValue == version {
    channel.removeChild(at: item.index)
}

let item = XMLElement(name: "item")
item.addChild(XMLElement(name: "title", stringValue: "Version \(version)"))
let date = DateFormatter()
date.locale = Locale(identifier: "en_US_POSIX")
date.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
item.addChild(XMLElement(name: "pubDate", stringValue: date.string(from: .now)))
for (name, value) in [
    ("version", version), ("shortVersionString", version),
    ("minimumSystemVersion", option("minimum-system")),
    ("releaseNotesLink", option("notes-url")),
] {
    item.addChild(XMLElement(name: "sparkle:\(name)", uri: sparkle).with(value))
}
let enclosure = XMLElement(name: "enclosure")
for (name, value) in [
    ("url", option("url")), ("sparkle:edSignature", option("signature")),
    ("length", option("length")), ("type", "application/octet-stream"),
] {
    enclosure.addAttribute(node(XMLNode.attribute(withName: name, stringValue: value)))
}
item.addChild(enclosure)

// Newest first, after the channel's own elements.
let firstItem = channel.elements(forName: "item").first?.index ?? channel.childCount
channel.insertChild(item, at: firstItem)
for old in channel.elements(forName: "item").dropFirst(keptItems) {
    channel.removeChild(at: old.index)
}

do {
    try document.xmlData(options: [.nodePrettyPrint]).write(
        to: URL(filePath: path), options: .atomic)
} catch {
    fail("cannot write \(path): \(error)")
}

extension XMLElement {
    /// The element with `value` as its text.
    func with(_ value: String) -> XMLElement {
        stringValue = value
        return self
    }
}
