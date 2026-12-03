#if DEBUG
    import AudioEngine
    import Foundation

    /// Under UI test, the tuner hears a synthesized A string 8 cents sharp
    /// instead of the microphone: no permission prompt, no sound device.
    @MainActor
    final class UITestStringSource: SampleSource {
        private var task: Task<Void, Never>?

        func start(receive: @escaping @Sendable ([Float], Double) -> Void) throws {
            let rate = 48_000.0
            let hertz = 110 * pow(2, 8.0 / 1_200)
            task = Task {
                var start = 0
                while !Task.isCancelled {
                    let block = (start..<start + 2_048).map { frame in
                        Float(0.3 * sin(2 * .pi * hertz * Double(frame) / rate))
                    }
                    start += 2_048
                    receive(block, rate)
                    try? await Task.sleep(for: .milliseconds(40))
                }
            }
        }

        func stop() {
            task?.cancel()
        }
    }
#endif
