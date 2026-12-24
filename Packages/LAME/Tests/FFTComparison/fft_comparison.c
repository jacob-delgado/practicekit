#ifdef HAVE_CONFIG_H
# include <config.h>
#endif

#include <math.h>
#include <stdlib.h>
#include <string.h>

#include "lame.h"
#include "machine.h"
#include "encoder.h"
#include "util.h"
#include "fft.h"

#include "FFTComparison.h"

// lame_fft.c's names for fft.c's functions, declared as fft.h declares
// them, so that a release that changes fft.h changes these too.
extern __typeof__(fft_long) lame_fft_long;
extern __typeof__(fft_short) lame_fft_short;
extern __typeof__(init_fft) lame_init_fft;

typedef struct {
    __typeof__(init_fft) *init;
    __typeof__(fft_long) *long_block;
    __typeof__(fft_short) *short_blocks;
} fft_functions;

static fft_functions functions_of(FFTImplementation implementation) {
    switch (implementation) {
    case FFTImplementationLAME:
        return (fft_functions){lame_init_fft, lame_fft_long, lame_fft_short};
    case FFTImplementationAccelerate:
        return (fft_functions){init_fft, fft_long, fft_short};
    }
    abort();
}

// An encoder's flags holding only what fft.h's functions read: the
// psychoacoustic constants, set up by `functions`' init_fft.
static lame_internal_flags *flags_set_up(fft_functions functions) {
    lame_internal_flags *const gfc = calloc(1, sizeof *gfc);
    if (gfc == NULL || (gfc->cd_psy = calloc(1, sizeof *gfc->cd_psy)) == NULL) {
        abort();
    }
    functions.init(gfc);
    return gfc;
}

static void free_flags(lame_internal_flags *gfc) {
    free(gfc->cd_psy);
    free(gfc);
}

void fft_comparison_long(FFTImplementation implementation, const float *left,
                         const float *right, int channel, float *transform) {
    fft_functions const functions = functions_of(implementation);
    lame_internal_flags *const gfc = flags_set_up(functions);
    const sample_t *const channels[2] = {left, right};
    functions.long_block(gfc, transform, channel, channels);
    free_flags(gfc);
}

void fft_comparison_short(FFTImplementation implementation, const float *left,
                          const float *right, int channel, float *transforms) {
    fft_functions const functions = functions_of(implementation);
    lame_internal_flags *const gfc = flags_set_up(functions);
    const sample_t *const channels[2] = {left, right};
    // Into the caller's numbers, as a copy of a local array would hide a block
    // fft_short didn't write behind whatever that array held.
    functions.short_blocks(gfc, (FLOAT (*)[BLKSIZE_s])transforms, channel, channels);
    free_flags(gfc);
}

void fft_comparison_windows(FFTImplementation implementation, float *long_window,
                            float *short_window) {
    lame_internal_flags *const gfc = flags_set_up(functions_of(implementation));
    memcpy(long_window, gfc->cd_psy->window, sizeof gfc->cd_psy->window);
    memcpy(short_window, gfc->cd_psy->window_s, sizeof gfc->cd_psy->window_s);
    free_flags(gfc);
}

void fft_comparison_exact_hartley(const double *windowed, int length, double *transform) {
    // cos t + sin t at each multiple of 2 pi / length: n k mod length picks t's.
    double *const cas = malloc((size_t)length * sizeof *cas);
    if (cas == NULL) {
        abort();
    }
    for (int multiple = 0; multiple < length; multiple++) {
        double const angle = 2 * M_PI * multiple / length;
        cas[multiple] = cos(angle) + sin(angle);
    }
    for (int frequency = 0; frequency < length; frequency++) {
        double sum = 0;
        for (int time = 0; time < length; time++) {
            sum += windowed[time] * cas[(time * frequency) & (length - 1)];
        }
        transform[frequency] = sum;
    }
    free(cas);
}
