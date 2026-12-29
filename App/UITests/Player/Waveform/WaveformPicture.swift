import CoreGraphics
import Vision
import XCTest

/// A picture of a waveform as drawn, to tell what is drawn on it that
/// accessibility doesn't see: the pointer's line and time, the playhead,
/// a loop's band. Columns are read near the bottom, under the shape of
/// the fixture's songs, whose tones never fill a lane.
struct WaveformPicture {
    /// Each pixel's color, 0xRRGGBB, row by row from the top.
    private let pixels: [UInt32]
    private let width: Int
    private let height: Int
    /// The picture as taken, for the times written on it.
    private let image: CGImage

    /// The waveform `element` as it is drawn now; nil when its picture
    /// can't be read.
    @MainActor
    init?(of element: XCUIElement) {
        guard
            let image = element.screenshot().image.cgImage(
                forProposedRect: nil, context: nil, hints: nil),
            let pixels = Self.colors(of: image)
        else { return nil }
        self.image = image
        self.pixels = pixels
        (width, height) = (image.width, image.height)
    }

    /// Whether the column `fraction` of the way across is drawn otherwise
    /// than in `other`: in most of the rows of the picture's bottom tenth,
    /// a pixel within two points of it differs. What didn't change is
    /// drawn alike to the bit, and a loop's band, the faintest thing
    /// drawn, differs by about 40 in a channel.
    func differs(at fraction: Double, from other: WaveformPicture) -> Bool {
        guard other.width == width, other.height == height else { return true }
        let center = Int(Double(width) * fraction)
        let reach = max(2, width / 400)
        let columns = max(0, center - reach)...min(width - 1, center + reach)
        let rows = (height * 9 / 10)..<(height - 1)
        let changed = rows.filter { row in
            columns.contains { column in
                Self.distance(pixel(column, row), other.pixel(column, row)) > 16
            }
        }
        return changed.count * 2 > rows.count
    }

    /// The times written on the picture, "0:32", in seconds.
    func times() -> [Int] {
        // Fast and in one language: the accurate level's first read took
        // a minute, loading what it reads prose with.
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: Self.enlarged(image), options: [:])
        do {
            try handler.perform([request])
        } catch {
            // Read as no time written: the assertion waiting on one then
            // fails, saying what it waited for.
            return []
        }
        return (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.flatMap { Self.seconds(in: $0.string) }
        }
    }

    private func pixel(_ column: Int, _ row: Int) -> UInt32 {
        pixels[row * width + column]
    }

    /// "1:04" as 64; nil for any other text.
    private static func seconds(in text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2, parts[1].count == 2, let minutes = Int(parts[0]),
            let seconds = Int(parts[1])
        else { return nil }
        return minutes * 60 + seconds
    }

    /// The largest difference of one channel between two colors.
    private static func distance(_ first: UInt32, _ second: UInt32) -> Int {
        [16, 8, 0].map { shift in
            abs(Int((first >> shift) & 0xFF) - Int((second >> shift) & 0xFF))
        }.max() ?? 0
    }

    /// `image` drawn three times as large, so a caption's figures are tall
    /// enough to read at one pixel a point, as on CI's display.
    private static func enlarged(_ image: CGImage) -> CGImage {
        let (width, height) = (image.width * 3, image.height * 3)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }

    /// Each pixel's color in `image`, 0xRRGGBB in sRGB, row by row from
    /// the top; nil when it can't be drawn.
    private static func colors(of image: CGImage) -> [UInt32]? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let (width, height) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        return stride(from: 0, to: bytes.count, by: 4).map { index in
            UInt32(bytes[index]) << 16 | UInt32(bytes[index + 1]) << 8 | UInt32(bytes[index + 2])
        }
    }
}
