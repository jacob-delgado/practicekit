/*
 * LAME's own fft.c, as released, with its functions renamed so that they
 * build beside AccelerateFFT's, which keep fft.h's names. Built only for
 * the tests: the app's LAME leaves fft.c out (NOTICE).
 */
#define fft_long lame_fft_long
#define fft_short lame_fft_short
#define init_fft lame_init_fft
#include "fft.c"
