import Foundation
import Library
import Testing

struct FileSizeTests {
    @Test(arguments: [672_800_000, 27_060_000_000, 1_500] as [Int64])
    func aSizeKeepsItsUnitOnItsLine(bytes: Int64) {
        // Act
        let size = bytes.formatted(.fileSize)

        // Assert: as Finder says it, held together where a line breaks
        #expect(size == bytes.formatted(.byteCount(style: .file)).replacing(" ", with: "\u{00A0}"))
        #expect(size.contains("\u{00A0}"))
        #expect(!size.contains(" "))
    }
}
