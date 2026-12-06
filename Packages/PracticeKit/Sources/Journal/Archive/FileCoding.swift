import Foundation

/// The JSON coding of PracticeKit's files (backups, reports): readable,
/// sorted keys, and dates in ISO 8601 with fractions of a second, so a
/// time read back is the time written.
public enum FileCoding {
    private static let style = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// An encoder for PracticeKit's files.
    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(style))
        }
        return encoder
    }

    /// A decoder for PracticeKit's files; it also reads dates without
    /// fractions.
    public static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            for format in [style, Date.ISO8601FormatStyle()] {
                do {
                    return try format.parse(text)
                } catch {
                    continue  // Not in this form: the next may read it.
                }
            }
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "\(text) is not an ISO 8601 date")
        }
        return decoder
    }
}
