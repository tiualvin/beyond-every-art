// Standalone sanitizer exercise, independent of XCTest and the Swift runtime.
#include "Pigment.h"
#include <assert.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { width = 173, height = 251, pixels = width * height, bytes = 4 * pixels };
static uint8_t guide[pixels], before[bytes], restored[bytes], printed[bytes], output[bytes];
static uint32_t state = UINT32_C(0x452b098);

static uint32_t sample(uint32_t limit) {
    state = 1664525u * state + 1013904223u;
    return (state >> 8) % limit;
}

static float radius(int size) {
    return size * (.16f + .68f * sample(101) * .01f);
}

static void snapshot(DPPaint *surface, DPRect *tiles) {
    int count = dpDirtyRegions(surface, tiles);
    assert(count >= 0 && count <= dpMaxRegions(surface));
    uint64_t digest = dpChecksum(dpPixels(surface), bytes);
    printf("%016" PRIx64 " %d\n", digest, count);
    dpMarkClean(surface);
}

int main(void) {
    for (size_t i = 0; i < pixels; ++i) {
        guide[i] = (uint8_t)sample(5);
        uint8_t alpha = (uint8_t)sample(256);
        for (int channel = 0; channel < 3; ++channel) {
            printed[i * 4 + channel] = (uint8_t)sample(alpha + 1);
        }
        printed[i * 4 + 3] = alpha;
    }
    DPPaint *surface = dpCreate(width, height, 3, guide);
    assert(surface);
    DPRect *tiles = calloc((size_t)dpMaxRegions(surface), sizeof(DPRect));
    assert(tiles);
    for (int i = 0; i < 3200; ++i) {
        memcpy(before, dpPixels(surface), bytes);
        DPStyle style = {(DPNib)(i % 5), sample(0x1000000), .01f * (5 + sample(96)),
                         (uint8_t)(i % 3), i % 11 == 0};
        int size = 1 + (int)sample(56);
        dpBegin(surface, style);
        DPTip a = {sample(58) + sample(100) * .01f, sample(84) + sample(100) * .01f, radius(size)};
        dpSweep(surface, a, a);
        for (int j = 1; j <= 8; ++j) {
            DPTip b = {a.x + ((int)sample(100) - 50) * .07f, a.y + ((int)sample(100) - 50) * .07f,
                       j % 4 == 1 ? radius(size) : a.radius};
            dpSweep(surface, a, b);
            a = b;
            if (j % 4 == 0) snapshot(surface, tiles);
        }
        if (i % 7 == 0) {
            dpCancel(surface);
            assert(!memcmp(before, dpPixels(surface), bytes));
        } else {
            DPPatch *patch = dpFinish(surface);
            assert(patch);
            memcpy(restored, dpPixels(surface), bytes);
            assert(dpCopyBefore(restored, bytes, patch));
            assert(!memcmp(restored, before, bytes));
            dpSwap(surface, patch);
            assert(!memcmp(before, dpPixels(surface), bytes));
            dpSwap(surface, patch);
            dpDestroyPatch(patch);
        }
        snapshot(surface, tiles);
        if (i % 17 == 0) {
            dpComposite(output, printed, dpPixels(surface), pixels, i % 2 == 0, i % 3 == 0);
            for (size_t p = 3; p < bytes; p += 4) assert(output[p] == 255);
            printf("%016" PRIx64 "\n", dpChecksum(output, bytes));
        }
    }
    free(tiles);
    dpDestroy(surface);
    return 0;
}
