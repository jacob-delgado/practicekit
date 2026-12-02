#ifndef SIGNALSMITH_SHIM_H
#define SIGNALSMITH_SHIM_H

#ifdef __cplusplus
extern "C" {
#endif

/// Offline, exact-length stretch of non-interleaved float audio.
/// `speed` < 1 slows down (output is inputLength / speed frames long).
/// `output` channels must each hold `outputLength` frames.
void ss_render(int channels, float sampleRate,
               const float *const *input, int inputLength,
               float *const *output, int outputLength,
               float semitones);

#ifdef __cplusplus
}
#endif

#endif
