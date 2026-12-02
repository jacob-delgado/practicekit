#include "signalsmith_shim.h"
#include "signalsmith-stretch/signalsmith-stretch.h"

#include <vector>

// Follows the README's exact fixed-length recipe: seek() the first
// inputLatency frames, process the rest plus inputLatency of silence,
// flush outputLatency frames, then drop the outputLatency pre-roll.
extern "C" void ss_render(int channels, float sampleRate,
                          const float *const *input, int inputLength,
                          float *const *output, int outputLength,
                          float semitones) {
    signalsmith::stretch::SignalsmithStretch<float> stretch;
    stretch.presetDefault(channels, sampleRate);
    stretch.setTransposeSemitones(semitones);

    const int inLatency = stretch.inputLatency();
    const int outLatency = stretch.outputLatency();
    const int seekLength = inLatency < inputLength ? inLatency : inputLength;

    std::vector<std::vector<float>> padded(channels);
    std::vector<std::vector<float>> scratch(channels);
    std::vector<const float *> seekPtrs(channels), procPtrs(channels);
    std::vector<float *> outPtrs(channels), flushPtrs(channels);
    const int procLength = inputLength - seekLength + inLatency;
    for (int c = 0; c < channels; ++c) {
        padded[c].assign(input[c] + seekLength, input[c] + inputLength);
        padded[c].resize(procLength, 0.0f);
        scratch[c].assign(outputLength + outLatency, 0.0f);
        seekPtrs[c] = input[c];
        procPtrs[c] = padded[c].data();
        outPtrs[c] = scratch[c].data();
        flushPtrs[c] = scratch[c].data() + outputLength;
    }

    const double rate = double(inputLength) / double(outputLength);
    stretch.seek(seekPtrs.data(), seekLength, rate);
    stretch.process(procPtrs.data(), procLength, outPtrs.data(), outputLength);
    stretch.flush(flushPtrs.data(), outLatency);

    for (int c = 0; c < channels; ++c) {
        for (int i = 0; i < outputLength; ++i) {
            output[c][i] = scratch[c][outLatency + i];
        }
    }
}
