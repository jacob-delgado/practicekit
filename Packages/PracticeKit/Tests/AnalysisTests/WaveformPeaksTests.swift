import Analysis
import Audio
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

    @Test func leftoverSamplesJoinTheLastBucket() {
        // Arrange: 5 samples into 2 buckets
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
}
