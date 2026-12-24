#ifndef FFT_COMPARISON_H
#define FFT_COMPARISON_H

// LAME's fft.h as two implementations give it, for the tests to compare:
// LAME's own fft.c, and AccelerateFFT, which the app builds in its place.
// Each call sets up an encoder's psychoacoustic constants with the
// implementation's init_fft, then runs one of its functions as LAME's
// psychoacoustic model does. Calls may run on several threads at once.

/// Which implementation of fft.h a call runs.
typedef enum __attribute__((enum_extensibility(closed))) FFTImplementation {
    /// LAME's own fft.c, as released.
    FFTImplementationLAME,
    /// AccelerateFFT, PracticeKit's, on vDSP.
    FFTImplementationAccelerate,
} FFTImplementation;

/// fft.h's lengths: a long block's samples (LAME's BLKSIZE), a short
/// block's (BLKSIZE_s), and the short blocks of a granule.
enum {
    fft_comparison_long_length = 1024,
    fft_comparison_short_length = 256,
    fft_comparison_short_blocks = 3,
};

/// fft_long: the long block's transform of channel `channel` (0, left, or
/// 1, right), each `fft_comparison_long_length` samples, into `transform`,
/// `fft_comparison_long_length` numbers.
void fft_comparison_long(FFTImplementation implementation, const float *left,
                         const float *right, int channel, float *transform);

/// fft_short: the short blocks' transforms of the same samples, into
/// `transforms`: `fft_comparison_short_blocks` of
/// `fft_comparison_short_length` numbers, one after another.
void fft_comparison_short(FFTImplementation implementation, const float *left,
                          const float *right, int channel, float *transforms);

/// init_fft's windows: the long block's, `fft_comparison_long_length`
/// numbers, into `long_window`, and the first half of the short blocks',
/// `fft_comparison_short_length / 2`, into `short_window`.
void fft_comparison_windows(FFTImplementation implementation, float *long_window,
                            float *short_window);

/// The exact Hartley transform the implementations compute, in double,
/// unscaled and in natural order: transform[k] = sum over n of
/// windowed[n] (cos t + sin t), t = 2 pi n k / length, each of `length`
/// numbers, which must be a power of two. A direct sum, the definition
/// itself, so that nothing in it is either implementation's.
void fft_comparison_exact_hartley(const double *windowed, int length, double *transform);

#endif
