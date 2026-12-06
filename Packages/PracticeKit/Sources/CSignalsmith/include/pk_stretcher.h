#ifndef PK_STRETCHER_H
#define PK_STRETCHER_H

// A C interface over Signalsmith Stretch, so Swift can drive it. Planar float
// buffers: `input[channel][frame]`. Not thread-safe: one stretcher belongs to
// one thread (the audio render thread, or one offline render).

#ifdef __cplusplus
extern "C" {
#endif

typedef struct PKStretcher PKStretcher;

PKStretcher *pk_stretcher_create(int channels, float sample_rate);
void pk_stretcher_destroy(PKStretcher *stretcher);

void pk_stretcher_set_transpose(PKStretcher *stretcher, float semitones);
int pk_stretcher_input_latency(const PKStretcher *stretcher);
int pk_stretcher_output_latency(const PKStretcher *stretcher);
void pk_stretcher_reset(PKStretcher *stretcher);

/// Primes the stretcher with input ahead of the playback position (after a
/// reset or a jump), so output starts without a fade-in.
void pk_stretcher_seek(PKStretcher *stretcher, const float *const *input, int frames,
                       double playback_rate);

/// Jumps: resets, then takes `frames` of input from the new position on
/// (`pk_stretcher_output_seek_length`), so the next output starts there at
/// full level, with no latency.
void pk_stretcher_output_seek(PKStretcher *stretcher, const float *const *input, int frames);

/// The input `pk_stretcher_output_seek` takes at `playback_rate`.
int pk_stretcher_output_seek_length(const PKStretcher *stretcher, double playback_rate);

/// Consumes `input_frames` and writes exactly `output_frames`; their ratio is
/// the playback speed.
void pk_stretcher_process(PKStretcher *stretcher, const float *const *input, int input_frames,
                          float *const *output, int output_frames);

/// Writes the output still pending after the last input.
void pk_stretcher_flush(PKStretcher *stretcher, float *const *output, int output_frames);

#ifdef __cplusplus
}
#endif

#endif
