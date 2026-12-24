/*
 *      LAME's FFTs for its psychoacoustic model, on Apple's Accelerate
 *
 *      Copyright (c) 2026 Jacob Delgado
 *
 * This file is part of PracticeKit's modified LAME 3.100. It replaces
 * LAME's libmp3lame/fft.c, which PracticeKit doesn't build. fft.c grants
 * no license of its own, and its header says it "may fall under the free
 * software foundation's restrictions"; Debian lists it as GPL. This file
 * is new code, on vDSP, that keeps fft.h's declarations and computes what
 * fft.c computes: the same windows, and the same Hartley transforms of the
 * windowed samples, in the same order and scale, to within float rounding.
 * Its two window loops are fft.c's init_fft's own lines, LAME's code for
 * the textbook Blackman and Hann windows, so that the windows match bit
 * for bit; nothing of fft.c's transform, Ron Mayer's FHT, is used.
 *
 * PracticeKit's changes to LAME, each dated, here and in its NOTICE; a
 * later change adds a line and keeps these:
 *   2026-12-24  libmp3lame/fft.c replaced by this file
 *               (github.com/jacob-delgado/practicekit/issues/564).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Library General Public
 * License as published by the Free Software Foundation; either
 * version 2 of the License, or (at your option) any later version.
 *
 * This library is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * Library General Public License for more details.
 *
 * You should have received a copy of the GNU Library General Public
 * License along with this library; if not, write to the
 * Free Software Foundation, Inc., 59 Temple Place - Suite 330,
 * Boston, MA 02111-1307, USA.
 */

#ifdef HAVE_CONFIG_H
# include <config.h>
#endif

#include <Accelerate/Accelerate.h>
#include <pthread.h>
#include <stdlib.h>

#include "lame.h"
#include "machine.h"
#include "encoder.h"
#include "util.h"
#include "fft.h"

/* vDSP's single-precision DFT reads and writes float; a FLOAT of double
 * would be narrowed here without a word. machine.h makes it float. */
_Static_assert(sizeof(FLOAT) == sizeof(float), "fft_accelerate.c computes in float");

/*
 * The model reads each transform as a Hartley transform of the windowed
 * samples h[0..N-1], unscaled:
 *
 *     H[k] = sum over n of h[n] * (cos(2 pi n k / N) + sin(2 pi n k / N))
 *
 * vDSP's real-to-complex DFT gives twice the Fourier transform,
 * 2 X[k] = 2 * sum over n of h[n] * e^(-2 pi i n k / N), so
 * H[k] = Re X[k] - Im X[k], and H[N - k] = Re X[k] + Im X[k].
 *
 * The two DFT setups are made once for the process and never destroyed.
 * Several encoders may run at once, each on its own thread, so they are
 * made under pthread_once, which runs make_setups exactly once and makes
 * its writes visible to every thread whose pthread_once call returns
 * (POSIX, "Memory Synchronization"). They are read only through setups(),
 * which calls pthread_once first, so no thread reads them unsynchronized,
 * and nothing writes them again. vDSP_DFT_Execute only reads a setup, and
 * may run on one from several threads at once (vDSP.h, "Multithreading");
 * every other array here is on the caller's stack.
 */

typedef struct {
    vDSP_DFT_Setup long_block;
    vDSP_DFT_Setup short_block;
} dft_setups;

static dft_setups shared_setups;
static pthread_once_t shared_setups_once = PTHREAD_ONCE_INIT;

static void
make_setups(void)
{
    shared_setups.long_block = vDSP_DFT_zrop_CreateSetup(NULL, BLKSIZE, vDSP_DFT_FORWARD);
    shared_setups.short_block = vDSP_DFT_zrop_CreateSetup(NULL, BLKSIZE_s, vDSP_DFT_FORWARD);
}

static dft_setups const *
setups(void)
{
    /* vDSP has these lengths, powers of two, so a setup is missing only
     * when a few kilobytes couldn't be allocated. fft.h's functions return
     * nothing, so there is no error to give, and going on would encode by
     * a psychoacoustic model of garbage. */
    if (pthread_once(&shared_setups_once, make_setups) != 0
        || shared_setups.long_block == NULL || shared_setups.short_block == NULL)
        abort();
    return &shared_setups;
}

/*
 * Replaces the N samples' even-indexed ones, in even[0..N/2-1], and
 * odd-indexed ones, in odd[0..N/2-1], by their DFT, and writes the
 * Hartley transform to hartley[0..N-1].
 */
static void
hartley_transform(vDSP_DFT_Setup setup, int length, float *even, float *odd, FLOAT *hartley)
{
    int const half = length / 2;
    int     k;

    /* In place: even becomes 2 Re X[k], odd 2 Im X[k], but for their
     * first numbers, 2 X[0] and 2 X[N/2], both real. */
    vDSP_DFT_Execute(setup, even, odd, even, odd);
    hartley[0] = 0.5f * even[0];
    hartley[half] = 0.5f * odd[0];
    for (k = 1; k < half; k++) {
        hartley[k] = 0.5f * (even[k] - odd[k]);
        hartley[length - k] = 0.5f * (even[k] + odd[k]);
    }
}

/* window_s holds the first half of the short blocks' window, which is
 * symmetric. */
static FLOAT
short_window(FLOAT const half[BLKSIZE_s / 2], int n)
{
    return n < BLKSIZE_s / 2 ? half[n] : half[BLKSIZE_s - 1 - n];
}

void
fft_short(lame_internal_flags const *const gfc,
          FLOAT x_real[3][BLKSIZE_s], int chn, const sample_t *const buffer[2])
{
    FLOAT const *const window_s = gfc->cd_psy->window_s;
    vDSP_DFT_Setup const setup = setups()->short_block;
    int     b, n;

    for (b = 0; b < 3; b++) {
        /* The three blocks start a third of a granule apart, the first a
         * third of one in. */
        sample_t const *const samples = buffer[chn] + (576 / 3) * (b + 1);
        _Alignas(16) float even[BLKSIZE_s / 2];
        _Alignas(16) float odd[BLKSIZE_s / 2];

        for (n = 0; n < BLKSIZE_s / 2; n++) {
            even[n] = short_window(window_s, 2 * n) * samples[2 * n];
            odd[n] = short_window(window_s, 2 * n + 1) * samples[2 * n + 1];
        }
        hartley_transform(setup, BLKSIZE_s, even, odd, x_real[b]);
    }
}

void
fft_long(lame_internal_flags const *const gfc,
         FLOAT x[BLKSIZE], int chn, const sample_t *const buffer[2])
{
    FLOAT const *const window = gfc->cd_psy->window;
    sample_t const *const samples = buffer[chn];
    _Alignas(16) float even[BLKSIZE / 2];
    _Alignas(16) float odd[BLKSIZE / 2];
    int     n;

    for (n = 0; n < BLKSIZE / 2; n++) {
        even[n] = window[2 * n] * samples[2 * n];
        odd[n] = window[2 * n + 1] * samples[2 * n + 1];
    }
    hartley_transform(setups()->long_block, BLKSIZE, even, odd, x);
}

/*
 * The windows, as fft.c makes them: Blackman for the long block, and Hann
 * for the short blocks, each sampled half a sample in. fft.c also pointed
 * gfc->fft_fht at its own transform, which only fft.c called; nothing
 * reads it now. The setups are made here, before the first block.
 */
void
init_fft(lame_internal_flags * const gfc)
{
    int     i;

    for (i = 0; i < BLKSIZE; i++)
        gfc->cd_psy->window[i] = 0.42 - 0.5 * cos(2 * PI * (i + .5) / BLKSIZE) +
            0.08 * cos(4 * PI * (i + .5) / BLKSIZE);

    for (i = 0; i < BLKSIZE_s / 2; i++)
        gfc->cd_psy->window_s[i] = 0.5 * (1.0 - cos(2.0 * PI * (i + 0.5) / BLKSIZE_s));

    (void) setups();
}
