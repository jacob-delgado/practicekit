import Analysis
import Audio
import Foundation
import Testing

struct WaveformPeaksTests {
    @Test func eachBucketHoldsTheLargestAbsoluteSampleAcrossChannels() {
        // Arrange
        let buffer = AudioSamples(
            channels: [[0.1, -0.5, 0.2, 0.0], [0.3, 0.1, -0.9, 0.05]], sampleRate: 4)

        // Act
        let peaks = WaveformPeaks(of: buffer, buckets: 2)

        // Assert
        #expect(peaks.values == [0.5, 0.9])
    }

    @Test func aBufferShorterThanTheBucketCountGetsOneBucketPerSample() {
        // Arrange
        let buffer = AudioSamples(channels: [[0.25, -0.75]], sampleRate: 2)

        // Act
        let peaks = WaveformPeaks(of: buffer, buckets: 10)

        // Assert
        #expect(peaks.values == [0.25, 0.75])
    }

    @Test func unevenBucketsStillCoverEverySample() {
        // Arrange: 5 samples into 2 buckets, of 2 and 3
        let buffer = AudioSamples(channels: [[0.1, 0.1, 0.1, 0.1, 0.8]], sampleRate: 5)

        // Act
        let peaks = WaveformPeaks(of: buffer, buckets: 2)

        // Assert
        #expect(peaks.values == [0.1, 0.8])
    }

    @Test func anEmptyBufferHasNoPeaks() {
        // Arrange
        let buffer = AudioSamples(channels: [[]], sampleRate: 48_000)

        // Act
        let peaks = WaveformPeaks(of: buffer, buckets: 100)

        // Assert
        #expect(peaks.values.isEmpty)
    }

    @Test(arguments: [51_200, 176_400, 60_001])
    func peaksCombinedFromFinerOnesMatchPeaksOfEverySample(frames: Int) {
        // Arrange: four stereo stems of `frames` frames, each its own wave,
        // with peaks in 12,800 buckets as the player keeps them; the 4-second
        // fixture's 176,400 frames don't divide evenly
        let stems = (1...4).map { stem in
            AudioSamples(
                channels: (0..<2).map { side in
                    (0..<frames).map {
                        Float(sin(Double($0 * stem + side * 7) / 97)) * 0.2 * Float(stem)
                    }
                }, sampleRate: 44_100)
        }
        let fine = stems.map { WaveformPeaks(of: $0, buckets: 12_800).values }
        let joined = AudioSamples(channels: stems.flatMap(\.channels), sampleRate: 44_100)

        // Act
        let combined = WaveformPeaks(combining: fine, into: 800)

        // Assert: the same as reading every sample again
        #expect(combined == WaveformPeaks(of: joined, buckets: 800))
    }

    @Test func combiningFewerPeaksThanBucketsKeepsEachOne() {
        // Arrange
        let fine: [[Float]] = [[0.1, 0.5, 0.2], [0.3, 0.1, 0.4]]

        // Act
        let combined = WaveformPeaks(combining: fine, into: 800)

        // Assert
        #expect(combined.values == [0.3, 0.5, 0.4])
    }
}
