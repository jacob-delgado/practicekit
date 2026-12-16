import CryptoKit
import Foundation
import PracticeVocabulary

extension SongID {
    /// The ID the sample song `name` always has, in previews and UI tests:
    /// the same at every launch, so what names a sample song by its folder
    /// (its history in a sample journal, a test's locked file) finds it.
    init(sampleNamed name: String) {
        let bytes = Array(Insecure.MD5.hash(data: Data(name.utf8)))
        self.init(
            UUID(
                uuid: (
                    bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                    bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14],
                    bytes[15]
                )))
    }
}
