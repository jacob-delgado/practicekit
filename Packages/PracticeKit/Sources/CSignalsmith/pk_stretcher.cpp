#include "pk_stretcher.h"

#include "signalsmith-stretch/signalsmith-stretch.h"

struct PKStretcher {
    signalsmith::stretch::SignalsmithStretch<float> stretch;
};

extern "C" PKStretcher *pk_stretcher_create(int channels, float sample_rate) {
    auto *stretcher = new PKStretcher();
    stretcher->stretch.presetDefault(channels, sample_rate);
    return stretcher;
}

extern "C" void pk_stretcher_destroy(PKStretcher *stretcher) { delete stretcher; }

extern "C" void pk_stretcher_set_transpose(PKStretcher *stretcher, float semitones) {
    stretcher->stretch.setTransposeSemitones(semitones);
}

extern "C" int pk_stretcher_input_latency(const PKStretcher *stretcher) {
    return stretcher->stretch.inputLatency();
}

extern "C" int pk_stretcher_output_latency(const PKStretcher *stretcher) {
    return stretcher->stretch.outputLatency();
}

extern "C" void pk_stretcher_reset(PKStretcher *stretcher) { stretcher->stretch.reset(); }

extern "C" void pk_stretcher_seek(PKStretcher *stretcher, const float *const *input, int frames,
                                  double playback_rate) {
    stretcher->stretch.seek(input, frames, playback_rate);
}

extern "C" void pk_stretcher_output_seek(PKStretcher *stretcher, const float *const *input,
                                         int frames) {
    stretcher->stretch.outputSeek(input, frames);
}

extern "C" int pk_stretcher_output_seek_length(const PKStretcher *stretcher,
                                               double playback_rate) {
    return stretcher->stretch.outputSeekLength(playback_rate);
}

extern "C" void pk_stretcher_process(PKStretcher *stretcher, const float *const *input,
                                     int input_frames, float *const *output, int output_frames) {
    stretcher->stretch.process(input, input_frames, output, output_frames);
}

extern "C" void pk_stretcher_flush(PKStretcher *stretcher, float *const *output,
                                   int output_frames) {
    stretcher->stretch.flush(output, output_frames);
}
