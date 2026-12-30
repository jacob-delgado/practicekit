import XCTest

/// Pictures of a window a test draws pixel by pixel, for the audit's
/// filter to judge: the app isn't launched, and the pixels are all there
/// is to read.
extension WindowPicture {
    /// A window at (100, 100), 20 by 10 points drawn at 2x: every fifth
    /// pixel `glyph`, the rest `ground`, its colors taken in turn, as a
    /// material's dither takes them.
    static func dotted(ground: [UInt32], glyph: UInt32) throws -> WindowPicture {
        try drawn(
            (0..<800).map { index in index % 5 == 0 ? glyph : ground[index % 5 % ground.count] },
            width: 40)
    }

    /// A window at (100, 100) drawn at 2x, `width` pixels wide, its
    /// pixels `colors`, 0xRRGGBB in sRGB, row by row from the top.
    static func drawn(_ colors: [UInt32], width: Int) throws -> WindowPicture {
        var bytes = colors.flatMap { color -> [UInt8] in
            [UInt8(color >> 16 & 0xFF), UInt8(color >> 8 & 0xFF), UInt8(color & 0xFF), 0xFF]
        }
        let height = colors.count / width
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let image = try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(
                CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            return try XCTUnwrap(context.makeImage())
        }
        return WindowPicture(
            image: image,
            window: CGRect(x: 100, y: 100, width: Double(width) / 2, height: Double(height) / 2))
    }
    /// A window of `ground`, white unless given, and in the text's `frame`
    /// (`offAWholePoint`, pixels 10 to 29 across and 5 to 12 down;
    /// `onAWholePoint`, rows 4 to 11) a square of `square` in its first
    /// seven columns, more pixels than the text's, as a cover or an icon
    /// beside a name draws one, and the text's strokes in `glyph` every
    /// third column from the twentieth.
    static func text(
        _ glyph: UInt32, beside square: UInt32, at frame: CGRect, on ground: UInt32 = 0xFFFFFF
    ) throws
        -> WindowPicture
    {
        let rows = Int((frame.minY - 100) * 2)..<Int((frame.maxY - 100) * 2)
        return try drawn(
            (0..<800).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                guard rows.contains(row) else { return ground }
                if (10..<17).contains(column) { return square }
                if (20..<30).contains(column), column % 3 == 2 { return glyph }
                return ground
            },
            width: 40)
    }
}
