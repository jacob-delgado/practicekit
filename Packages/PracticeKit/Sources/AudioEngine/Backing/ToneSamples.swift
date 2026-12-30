import Darwin

/// A sound's samples, handed from the main actor to the render thread:
/// the main actor keeps every one it hands over until the render thread
/// has let it go (`ReferenceTone`), so dropping one there never frees it.
/// A debug build checks that it never does: freeing on the render thread
/// can block it, and the sanitizers don't see it, as the release that
/// frees is atomic.
final class ToneSamples: Sendable {
    let samples: [Float]

    init(_ samples: [Float]) {
        self.samples = samples
    }

    deinit {
        assert(!RenderThreadMark.isRendering, "a tone's samples freed on the render thread")
    }
}

/// Marks the thread a render block runs on, while it runs, in a debug
/// build, so what the render thread must never free can check in its
/// deinit that it isn't being freed there. A release build marks nothing,
/// and says no thread is rendering.
enum RenderThreadMark {
    /// Runs `render` with the thread marked as rendering.
    static func whileRendering<Result>(_ render: () -> Result) -> Result {
        #if DEBUG
            mark(UnsafeRawPointer(bitPattern: 1))
            defer { mark(nil) }
        #endif
        return render()
    }

    /// Whether the thread is inside ``whileRendering(_:)``.
    static var isRendering: Bool {
        #if DEBUG
            pthread_getspecific(key) != nil
        #else
            false
        #endif
    }

    #if DEBUG
        /// The thread-specific slot the mark is kept in, made once:
        /// setting and reading it neither locks nor allocates.
        private static let key: pthread_key_t = {
            var key = pthread_key_t()
            let made = pthread_key_create(&key, nil)
            assert(made == 0, "no thread-specific key for the render thread's mark")
            return key
        }()

        private static func mark(_ value: UnsafeRawPointer?) {
            let set = pthread_setspecific(key, value)
            assert(set == 0, "the render thread's mark not set")
        }
    #endif
}
