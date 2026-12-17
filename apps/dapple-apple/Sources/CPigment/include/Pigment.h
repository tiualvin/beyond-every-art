#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

typedef struct DPPaint DPPaint;
typedef struct DPPatch DPPatch;

typedef enum {
    DPInk, DPPencil, DPMarker, DPPastel, DPWash
} DPNib;

typedef struct {
    DPNib nib;
    uint32_t rgb;
    float opacity;
    uint8_t region; // zero means unrestricted within the printed bounds
    bool erase;
} DPStyle;

typedef struct { float x, y, radius; } DPTip;
typedef struct { int x, y, width, height; } DPRect;

DPPaint *dpCreate(int width, int height, int scale, const uint8_t *labels);
void dpDestroy(DPPaint *surface);
const uint8_t *dpPixels(const DPPaint *surface);
// Only advances when a sweep changes at least one working-layer byte.
uint64_t dpInkRevision(const DPPaint *surface);

void dpBegin(DPPaint *surface, DPStyle style);
void dpSweep(DPPaint *surface, DPTip a, DPTip b);
void dpCancel(DPPaint *surface);
DPPatch *dpFinish(DPPaint *surface);
void dpCommitWithoutPatch(DPPaint *surface);
void dpDestroyPatch(DPPatch *patch);
size_t dpPatchCost(const DPPatch *patch);
void dpSwap(DPPaint *surface, DPPatch *patch);

// A disposable cache can reconstruct an earlier image without touching the
// live surface, undo history or authoritative stroke files.
bool dpCopyBefore(uint8_t *destination, size_t count, const DPPatch *patch);
bool dpRestorePixels(DPPaint *surface, const uint8_t *pixels, size_t count);
uint64_t dpChecksum(const uint8_t *data, size_t count);

int dpMaxRegions(const DPPaint *surface);
int dpDirtyRegions(const DPPaint *surface, DPRect *out);
void dpMarkClean(DPPaint *surface);
void dpInvalidate(DPPaint *surface);

// The print texture stores the supplied starter RGB and extracted line alpha.
// Pixels in the working layer are premultiplied RGBA, independent of the print.
void dpPreparePrint(uint8_t *rgba, const uint8_t *guide, size_t pixelCount);
void dpComposite(uint8_t *out, const uint8_t *print, const uint8_t *paint,
                 size_t pixelCount, bool starter, bool lineDrawing);
